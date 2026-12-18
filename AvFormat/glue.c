/*
 * AvFormat glue — demux + mux + custom AVIO surface.
 *
 * `AVFormatContext*` ownership follows the mbt-linux GObject law:
 * the MoonBit value is a `moonbit_make_external_object` payload holding
 * the raw pointer; its finalizer is Class A (direct, non-blocking, no
 * MoonBit upcall). It is deliberately NOT a `#external` MoonBit type.
 *
 * Input (`FormatContext`):
 *  - Path-based: `avformat_open_input` + `avformat_close_input`.
 *  - In-memory: a C-owned copy of the caller Bytes is wrapped in a
 *    custom `AVIOContext` (read/seek, no MoonBit upcall). The copy
 *    lives until `close()` / finalizer so the original Bytes may drop.
 *
 * Output (`FormatOutputContext`):
 *  - Path: `avformat_alloc_output_context2` + `avio_open`.
 *  - Memory: `avio_open_dyn_buf`; `finalize` collects muxed Bytes.
 *
 * Struct fields are read here in C, never via a MoonBit-side layout.
 *
 * Error channel: open helpers write the AVERROR code into the
 * caller-owned FixedArray[Int32] `errbuf` (index 0); no globals.
 *
 * Cross-package C contract consumed here (implemented in AvCodec/glue.c):
 *  - `void *mbt_avcodec_packet_new_raw(void)` / `mbt_avcodec_wrap_packet`
 *  - `void *mbt_avcodec_packet_ptr(moonbit_value_t handle)` is called from
 *    MoonBit (not this file) so path-only consumers like examples/pipeline
 *    do not need the mux write symbols at link time.
 */

#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <direct.h>
#else
#include <sys/stat.h>
#endif

#include <libavcodec/avcodec.h>
#include <libavcodec/packet.h>
#include <libavformat/avformat.h>
#include <libavformat/avio.h>
#include <libavutil/channel_layout.h>
#include <libavutil/common.h>
#include <libavutil/dict.h>
#include <libavutil/error.h>
#include <libavutil/intreadwrite.h>
#include <libavutil/mem.h>
#include <libavutil/samplefmt.h>
#include <libavutil/time.h>
#include <moonbit.h>

typedef void *moonbit_value_t;

extern moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s);
extern char *mbt_ffmpeg_path_to_cstr(moonbit_bytes_t b, char *stack_buf,
                                     size_t stack_cap, int *heap_flag,
                                     int32_t *errnum);
extern void mbt_ffmpeg_free_cstr(char *p, int heap_flag);
extern const void *mbt_ffmpeg_bytes_ptr(moonbit_bytes_t b);
extern size_t mbt_ffmpeg_bytes_len(moonbit_bytes_t b);

static int32_t *mbt_err_slot(void *errbuf) {
  if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
    return (int32_t *)errbuf;
  }
  return NULL;
}

static void mbt_set_err(void *errbuf, int32_t code) {
  int32_t *slot = mbt_err_slot(errbuf);
  if (slot != NULL) {
    *slot = code;
  }
}

/* ------------------------------------------------------------------ */
/* In-memory AVIO (owned buffer; no MoonBit upcall)                    */
/* ------------------------------------------------------------------ */

typedef struct {
  uint8_t *data;
  int64_t size;
  int64_t pos;
} mbt_mem_avio_t;

static int mbt_mem_read(void *opaque, uint8_t *buf, int buf_size) {
  mbt_mem_avio_t *m = (mbt_mem_avio_t *)opaque;
  if (m == NULL || buf == NULL || buf_size <= 0) {
    return AVERROR(EINVAL);
  }
  int64_t rem = m->size - m->pos;
  if (rem <= 0) {
    return AVERROR_EOF;
  }
  int n = buf_size < rem ? buf_size : (int)rem;
  memcpy(buf, m->data + m->pos, (size_t)n);
  m->pos += n;
  return n;
}

static int64_t mbt_mem_seek(void *opaque, int64_t offset, int whence) {
  mbt_mem_avio_t *m = (mbt_mem_avio_t *)opaque;
  if (m == NULL) {
    return AVERROR(EINVAL);
  }
  if (whence == AVSEEK_SIZE) {
    return m->size;
  }
  int64_t next = m->pos;
  if (whence == SEEK_SET) {
    next = offset;
  } else if (whence == SEEK_CUR) {
    next = m->pos + offset;
  } else if (whence == SEEK_END) {
    next = m->size + offset;
  } else {
    return AVERROR(EINVAL);
  }
  if (next < 0 || next > m->size) {
    return AVERROR(EINVAL);
  }
  m->pos = next;
  return m->pos;
}

static void mbt_free_mem_avio(AVIOContext *avio, mbt_mem_avio_t *mem) {
  if (avio != NULL) {
    av_freep(&avio->buffer);
    avio_context_free(&avio);
  }
  if (mem != NULL) {
    av_free(mem->data);
    av_free(mem);
  }
}

/* ------------------------------------------------------------------ */
/* FormatContext external-object handle (input / demux)                */
/* ------------------------------------------------------------------ */

typedef struct {
  AVFormatContext *ctx;
  AVIOContext *avio; /* custom IO; NULL for path-based input */
  mbt_mem_avio_t *mem;
  void *custom_io;
  int32_t custom_io_id;
  int64_t timeout_us;
  int64_t start_us;
} mbt_format_context_t;

static int mbt_interrupt_cb(void *opaque) {
  mbt_format_context_t *h = (mbt_format_context_t *)opaque;
  if (h == NULL || h->timeout_us <= 0) {
    return 0;
  }
  return av_gettime_relative() - h->start_us > h->timeout_us;
}

static void mbt_arm_interrupt(mbt_format_context_t *h) {
  if (h != NULL && h->timeout_us > 0) {
    h->start_us = av_gettime_relative();
  }
}

static void mbt_format_context_close_inner(mbt_format_context_t *h) {
  if (h == NULL) {
    return;
  }
  if (h->ctx != NULL) {
    if (h->avio != NULL && h->ctx->pb == h->avio) {
      h->ctx->pb = NULL;
    }
    avformat_close_input(&h->ctx);
    h->ctx = NULL;
  }
  mbt_free_mem_avio(h->avio, h->mem);
  h->avio = NULL;
  h->mem = NULL;
  if (h->custom_io != NULL) {
    av_free(h->custom_io);
    h->custom_io = NULL;
  }
  h->custom_io_id = 0;
}

static void mbt_format_context_finalize(void *p) {
  mbt_format_context_close_inner((mbt_format_context_t *)p);
}

static moonbit_value_t mbt_wrap_format_context(AVFormatContext *ctx,
                                               AVIOContext *avio,
                                               mbt_mem_avio_t *mem) {
  mbt_format_context_t *h = (mbt_format_context_t *)moonbit_make_external_object(
      mbt_format_context_finalize, sizeof(mbt_format_context_t));
  h->ctx = ctx;
  h->avio = avio;
  h->mem = mem;
  h->custom_io = NULL;
  h->custom_io_id = 0;
  h->timeout_us = 0;
  h->start_us = 0;
  return (moonbit_value_t)h;
}

static AVFormatContext *mbt_unwrap(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  return ((mbt_format_context_t *)obj)->ctx;
}

static AVStream *mbt_stream(AVFormatContext *ctx, int32_t index) {
  if (ctx == NULL || index < 0 || (unsigned)index >= ctx->nb_streams ||
      ctx->streams[index] == NULL) {
    return NULL;
  }
  return ctx->streams[index];
}

/*
 * avformat_open_input(path, NULL, NULL). Returns a wrapped handle as an
 * opaque pointer (NULL on failure, with *errbuf[0] = AVERROR code).
 */
void *mbt_avformat_open(moonbit_bytes_t path, void *errbuf) {
  mbt_set_err(errbuf, 0);
  char stack_buf[512];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *url = mbt_ffmpeg_path_to_cstr(path, stack_buf, sizeof(stack_buf),
                                      &heap_flag, &errnum);
  if (url == NULL) {
    mbt_set_err(errbuf, errnum);
    return NULL;
  }
  AVFormatContext *ctx = NULL;
  int ret = avformat_open_input(&ctx, url, NULL, NULL);
  mbt_ffmpeg_free_cstr(url, heap_flag);
  if (ret < 0) {
    mbt_set_err(errbuf, ret);
    return NULL;
  }
  return mbt_wrap_format_context(ctx, NULL, NULL);
}

/*
 * In-memory demux: copy `data` into a C-owned buffer, wrap it in a
 * custom AVIOContext, and open with optional `hint` (input format name,
 * empty = auto-detect). The copy is freed by close/finalizer.
 */
void *mbt_avformat_open_bytes(moonbit_bytes_t data, moonbit_bytes_t hint,
                              void *errbuf) {
  mbt_set_err(errbuf, 0);
  size_t n = mbt_ffmpeg_bytes_len(data);
  if (n == 0 || mbt_ffmpeg_bytes_ptr(data) == NULL) {
    mbt_set_err(errbuf, AVERROR(EINVAL));
    return NULL;
  }

  mbt_mem_avio_t *mem = (mbt_mem_avio_t *)av_mallocz(sizeof(*mem));
  if (mem == NULL) {
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }
  mem->data = (uint8_t *)av_malloc(n);
  if (mem->data == NULL) {
    av_free(mem);
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }
  memcpy(mem->data, mbt_ffmpeg_bytes_ptr(data), n);
  mem->size = (int64_t)n;
  mem->pos = 0;

  unsigned char *avio_buf = (unsigned char *)av_malloc(4096);
  if (avio_buf == NULL) {
    mbt_free_mem_avio(NULL, mem);
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }
  AVIOContext *avio = avio_alloc_context(avio_buf, 4096, 0, mem, mbt_mem_read,
                                         NULL, mbt_mem_seek);
  if (avio == NULL) {
    av_free(avio_buf);
    mbt_free_mem_avio(NULL, mem);
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }

  const AVInputFormat *iformat = NULL;
  char hstack[128];
  int hheap = 0;
  int32_t herr = 0;
  char *hstr = NULL;
  if (mbt_ffmpeg_bytes_len(hint) > 0) {
    hstr = mbt_ffmpeg_path_to_cstr(hint, hstack, sizeof(hstack), &hheap, &herr);
    if (hstr == NULL) {
      mbt_free_mem_avio(avio, mem);
      mbt_set_err(errbuf, herr);
      return NULL;
    }
    iformat = av_find_input_format(hstr);
    mbt_ffmpeg_free_cstr(hstr, hheap);
    if (iformat == NULL) {
      mbt_free_mem_avio(avio, mem);
      mbt_set_err(errbuf, AVERROR_DEMUXER_NOT_FOUND);
      return NULL;
    }
  }

  AVFormatContext *ctx = avformat_alloc_context();
  if (ctx == NULL) {
    mbt_free_mem_avio(avio, mem);
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }
  ctx->pb = avio;
  ctx->flags |= AVFMT_FLAG_CUSTOM_IO;

  int ret = avformat_open_input(&ctx, NULL, iformat, NULL);
  if (ret < 0) {
    /* User-supplied context is freed on failure; pb is not closed
     * because AVFMT_FLAG_CUSTOM_IO is set. */
    mbt_free_mem_avio(avio, mem);
    mbt_set_err(errbuf, ret);
    return NULL;
  }
  return mbt_wrap_format_context(ctx, avio, mem);
}

void mbt_avformat_close(moonbit_value_t obj) {
  mbt_format_context_close_inner((mbt_format_context_t *)obj);
}

int32_t mbt_ffmpeg_is_null(void *p) { return p == NULL ? 1 : 0; }

moonbit_value_t mbt_ffmpeg_assume_format_context(void *p) {
  return (moonbit_value_t)p;
}

int32_t mbt_avformat_find_stream_info(moonbit_value_t obj) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL) {
    return AVERROR(EINVAL);
  }
  return avformat_find_stream_info(ctx, NULL);
}

int32_t mbt_avformat_stream_count(moonbit_value_t obj) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  return ctx == NULL ? 0 : (int32_t)ctx->nb_streams;
}

moonbit_bytes_t mbt_avformat_format_name(moonbit_value_t obj) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL || ctx->iformat == NULL || ctx->iformat->name == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  return mbt_ffmpeg_copy_cstring(ctx->iformat->name);
}

moonbit_bytes_t mbt_avformat_stream_codec_name(moonbit_value_t obj,
                                               int32_t index) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  AVStream *st = mbt_stream(ctx, index);
  if (st == NULL || st->codecpar == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  return mbt_ffmpeg_copy_cstring(avcodec_get_name(st->codecpar->codec_id));
}

int64_t mbt_avformat_stream_duration(moonbit_value_t obj, int32_t index) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  if (st == NULL) {
    return INT64_MIN;
  }
  return st->duration;
}

int64_t mbt_avformat_duration(moonbit_value_t obj) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  return ctx == NULL ? -1 : ctx->duration;
}

int32_t mbt_avformat_stream_codec_id(moonbit_value_t obj, int32_t index) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  if (st == NULL || st->codecpar == NULL) {
    return -1;
  }
  return (int32_t)st->codecpar->codec_id;
}

int32_t mbt_avformat_stream_width(moonbit_value_t obj, int32_t index) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  if (st == NULL || st->codecpar == NULL) {
    return 0;
  }
  return st->codecpar->width;
}

int32_t mbt_avformat_stream_height(moonbit_value_t obj, int32_t index) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  if (st == NULL || st->codecpar == NULL) {
    return 0;
  }
  return st->codecpar->height;
}

int32_t mbt_avformat_stream_media_type(moonbit_value_t obj, int32_t index) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  if (st == NULL || st->codecpar == NULL) {
    return -1000;
  }
  return (int32_t)st->codecpar->codec_type;
}

int64_t mbt_avformat_stream_time_base_num(moonbit_value_t obj, int32_t index) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  return st == NULL ? 0 : (int64_t)st->time_base.num;
}

int64_t mbt_avformat_stream_time_base_den(moonbit_value_t obj, int32_t index) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  return st == NULL ? 0 : (int64_t)st->time_base.den;
}

int64_t mbt_avformat_stream_nb_frames(moonbit_value_t obj, int32_t index) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  return st == NULL ? 0 : st->nb_frames;
}

int64_t mbt_avformat_stream_avg_frame_rate_num(moonbit_value_t obj,
                                               int32_t index) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  return st == NULL ? 0 : (int64_t)st->avg_frame_rate.num;
}

int64_t mbt_avformat_stream_avg_frame_rate_den(moonbit_value_t obj,
                                               int32_t index) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  return st == NULL ? 0 : (int64_t)st->avg_frame_rate.den;
}

int32_t mbt_avformat_stream_metadata_count(moonbit_value_t obj, int32_t index) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  if (st == NULL || st->metadata == NULL) {
    return 0;
  }
  return av_dict_count(st->metadata);
}

static const AVDictionaryEntry *mbt_dict_nth(AVDictionary *dict, int32_t n) {
  const AVDictionaryEntry *e = NULL;
  int32_t i = 0;
  while ((e = av_dict_iterate(dict, e)) != NULL) {
    if (i == n) {
      return e;
    }
    i++;
  }
  return NULL;
}

moonbit_bytes_t mbt_avformat_stream_metadata_key(moonbit_value_t obj,
                                                 int32_t index, int32_t n) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  const AVDictionaryEntry *e =
      st == NULL ? NULL : mbt_dict_nth(st->metadata, n);
  return mbt_ffmpeg_copy_cstring(e == NULL ? "" : e->key);
}

moonbit_bytes_t mbt_avformat_stream_metadata_value(moonbit_value_t obj,
                                                   int32_t index, int32_t n) {
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  const AVDictionaryEntry *e =
      st == NULL ? NULL : mbt_dict_nth(st->metadata, n);
  return mbt_ffmpeg_copy_cstring(e == NULL || e->value == NULL ? "" : e->value);
}

moonbit_bytes_t mbt_avformat_stream_metadata_get(moonbit_value_t obj,
                                                 int32_t index,
                                                 moonbit_bytes_t key,
                                                 void *foundbuf) {
  mbt_set_err(foundbuf, 0);
  AVStream *st = mbt_stream(mbt_unwrap(obj), index);
  if (st == NULL || st->metadata == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  char kstack[256];
  int kheap = 0;
  int32_t errnum = 0;
  char *k = mbt_ffmpeg_path_to_cstr(key, kstack, sizeof(kstack), &kheap,
                                    &errnum);
  if (k == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  const AVDictionaryEntry *entry = av_dict_get(st->metadata, k, NULL, 0);
  mbt_ffmpeg_free_cstr(k, kheap);
  if (entry == NULL || entry->value == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  mbt_set_err(foundbuf, 1);
  return mbt_ffmpeg_copy_cstring(entry->value);
}

int32_t mbt_avformat_find_best_stream(moonbit_value_t obj,
                                      int32_t media_type) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL) {
    return AVERROR(EINVAL);
  }
  const AVCodec *decoder = NULL;
  int32_t idx = av_find_best_stream(ctx, (enum AVMediaType)media_type, -1, -1,
                                    &decoder, 0);
  (void)decoder;
  return idx;
}

int32_t mbt_avformat_seek_frame(moonbit_value_t obj, int32_t stream_index,
                                int64_t timestamp, int32_t flags) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL) {
    return AVERROR(EINVAL);
  }
  mbt_arm_interrupt((mbt_format_context_t *)obj);
  return av_seek_frame(ctx, stream_index, timestamp, flags);
}

int32_t mbt_avformat_read_frame(moonbit_value_t obj, void *raw_pkt) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL || raw_pkt == NULL) {
    return AVERROR(EINVAL);
  }
  mbt_arm_interrupt((mbt_format_context_t *)obj);
  return av_read_frame(ctx, (AVPacket *)raw_pkt);
}

int32_t mbt_avformat_set_timeout_ms(moonbit_value_t obj, int64_t timeout_ms) {
  mbt_format_context_t *h = (mbt_format_context_t *)obj;
  if (h == NULL || h->ctx == NULL || timeout_ms < 0) {
    return AVERROR(EINVAL);
  }
  h->timeout_us = timeout_ms * 1000;
  h->start_us = av_gettime_relative();
  h->ctx->interrupt_callback.callback = mbt_interrupt_cb;
  h->ctx->interrupt_callback.opaque = h;
  return 0;
}

int32_t mbt_avformat_eof_code(void) { return AVERROR_EOF; }

void mbt_avformat_free_raw_packet(void *raw_pkt) {
  AVPacket *pkt = (AVPacket *)raw_pkt;
  av_packet_free(&pkt);
}

/* Test helper: slurp a filesystem path into MoonBit Bytes. */
moonbit_bytes_t mbt_avformat_slurp_path(moonbit_bytes_t path, void *errbuf) {
  mbt_set_err(errbuf, 0);
  char stack_buf[512];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *url = mbt_ffmpeg_path_to_cstr(path, stack_buf, sizeof(stack_buf),
                                      &heap_flag, &errnum);
  if (url == NULL) {
    mbt_set_err(errbuf, errnum);
    return moonbit_make_bytes_raw(0);
  }
  FILE *f = fopen(url, "rb");
  mbt_ffmpeg_free_cstr(url, heap_flag);
  if (f == NULL) {
    mbt_set_err(errbuf, AVERROR(errno == 0 ? ENOENT : errno));
    return moonbit_make_bytes_raw(0);
  }
  if (fseek(f, 0, SEEK_END) != 0) {
    fclose(f);
    mbt_set_err(errbuf, AVERROR(EIO));
    return moonbit_make_bytes_raw(0);
  }
  long sz = ftell(f);
  if (sz < 0 || sz > INT32_MAX) {
    fclose(f);
    mbt_set_err(errbuf, AVERROR(EINVAL));
    return moonbit_make_bytes_raw(0);
  }
  if (fseek(f, 0, SEEK_SET) != 0) {
    fclose(f);
    mbt_set_err(errbuf, AVERROR(EIO));
    return moonbit_make_bytes_raw(0);
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)sz);
  if (out == NULL) {
    fclose(f);
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return moonbit_make_bytes_raw(0);
  }
  size_t n = fread(out, 1, (size_t)sz, f);
  fclose(f);
  if (n != (size_t)sz) {
    mbt_set_err(errbuf, AVERROR(EIO));
    return moonbit_make_bytes_raw(0);
  }
  return out;
}

int32_t mbt_avformat_mkdir(moonbit_bytes_t path) {
  char stack_buf[512];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *url = mbt_ffmpeg_path_to_cstr(path, stack_buf, sizeof(stack_buf),
                                      &heap_flag, &errnum);
  int rc;
  if (url == NULL) {
    return errnum == 0 ? AVERROR(EINVAL) : errnum;
  }
#ifdef _WIN32
  rc = _mkdir(url);
#else
  rc = mkdir(url, 0755);
#endif
  mbt_ffmpeg_free_cstr(url, heap_flag);
  if (rc != 0 && errno != EEXIST) {
    return AVERROR(errno == 0 ? EIO : errno);
  }
  return 0;
}

int32_t mbt_avformat_unlink(moonbit_bytes_t path) {
  char stack_buf[512];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *url = mbt_ffmpeg_path_to_cstr(path, stack_buf, sizeof(stack_buf),
                                      &heap_flag, &errnum);
  int rc;
  if (url == NULL) {
    return errnum == 0 ? AVERROR(EINVAL) : errnum;
  }
  rc = remove(url);
  mbt_ffmpeg_free_cstr(url, heap_flag);
  if (rc != 0) {
    return AVERROR(errno == 0 ? ENOENT : errno);
  }
  return 0;
}

/* ------------------------------------------------------------------ */
/* FormatOutputContext external-object handle (mux)                    */
/* ------------------------------------------------------------------ */

typedef struct {
  AVFormatContext *ctx;
  int is_memory;
  int is_custom_io;
  int32_t custom_io_id;
  void *custom_io;
  int header_written;
  int trailer_written;
} mbt_output_context_t;

static void mbt_output_close_inner(mbt_output_context_t *h, int write_trailer) {
  if (h == NULL || h->ctx == NULL) {
    return;
  }
  AVFormatContext *ctx = h->ctx;
  if (write_trailer && h->header_written && !h->trailer_written) {
    av_write_trailer(ctx);
    h->trailer_written = 1;
  }
  if (h->is_memory) {
    if (ctx->pb != NULL) {
      uint8_t *buf = NULL;
      avio_close_dyn_buf(ctx->pb, &buf);
      ctx->pb = NULL;
      av_free(buf);
    }
  } else if (h->is_custom_io) {
    if (ctx->pb != NULL) {
      if (write_trailer) {
        avio_flush(ctx->pb);
      }
      av_freep(&ctx->pb->buffer);
      avio_context_free(&ctx->pb);
    }
    if (h->custom_io != NULL) {
      av_free(h->custom_io);
      h->custom_io = NULL;
    }
    h->custom_io_id = 0;
  } else if (ctx->pb != NULL && ctx->oformat != NULL &&
             !(ctx->oformat->flags & AVFMT_NOFILE)) {
    avio_closep(&ctx->pb);
  }
  avformat_free_context(ctx);
  h->ctx = NULL;
}

static void mbt_output_finalize(void *p) {
  mbt_output_close_inner((mbt_output_context_t *)p, 0);
}

static moonbit_value_t mbt_wrap_output(AVFormatContext *ctx, int is_memory) {
  mbt_output_context_t *h = (mbt_output_context_t *)moonbit_make_external_object(
      mbt_output_finalize, sizeof(mbt_output_context_t));
  h->ctx = ctx;
  h->is_memory = is_memory;
  h->is_custom_io = 0;
  h->custom_io_id = 0;
  h->custom_io = NULL;
  h->header_written = 0;
  h->trailer_written = 0;
  return (moonbit_value_t)h;
}

static AVFormatContext *mbt_unwrap_output(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  return ((mbt_output_context_t *)obj)->ctx;
}

static mbt_output_context_t *mbt_output_handle(moonbit_value_t obj) {
  return (mbt_output_context_t *)obj;
}

static AVStream *mbt_out_stream(AVFormatContext *ctx, int32_t index) {
  return mbt_stream(ctx, index);
}

/* Assign a container-native codec tag. MPEG-4 in AVI needs 'FMP4';
 * MPEG-4 in MP4/MOV needs 'mp4v'. Otherwise use the muxer's tag list
 * when the stream has no tag yet. */
static void mbt_assign_codec_tag(AVFormatContext *ctx, AVStream *st) {
  unsigned int tag;
  const char *name;
  if (ctx == NULL || ctx->oformat == NULL || st == NULL ||
      st->codecpar == NULL) {
    return;
  }
  name = ctx->oformat->name;
  if (st->codecpar->codec_id == AV_CODEC_ID_MPEG4 && name != NULL) {
    if (strcmp(name, "avi") == 0) {
      st->codecpar->codec_tag = MKTAG('F', 'M', 'P', '4');
      return;
    }
    if (strcmp(name, "mp4") == 0 || strcmp(name, "mov") == 0 ||
        strcmp(name, "ipod") == 0) {
      st->codecpar->codec_tag = MKTAG('m', 'p', '4', 'v');
      return;
    }
  }
  if (st->codecpar->codec_tag != 0) {
    return;
  }
  if (ctx->oformat->codec_tag != NULL) {
    tag = av_codec_get_tag(ctx->oformat->codec_tag, st->codecpar->codec_id);
    if (tag != 0) {
      st->codecpar->codec_tag = tag;
    }
  }
}

moonbit_value_t mbt_ffmpeg_assume_output_context(void *p) {
  return (moonbit_value_t)p;
}

void *mbt_avformat_open_output_path_fmt(moonbit_bytes_t path,
                                        moonbit_bytes_t format_name,
                                        void *errbuf) {
  mbt_set_err(errbuf, 0);
  char stack_buf[512];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *url = mbt_ffmpeg_path_to_cstr(path, stack_buf, sizeof(stack_buf),
                                      &heap_flag, &errnum);
  if (url == NULL) {
    mbt_set_err(errbuf, errnum);
    return NULL;
  }
  char fstack[128];
  int fheap = 0;
  int32_t ferr = 0;
  char *fmt = NULL;
  const char *fmt_arg = NULL;
  if (mbt_ffmpeg_bytes_len(format_name) > 0) {
    fmt = mbt_ffmpeg_path_to_cstr(format_name, fstack, sizeof(fstack), &fheap,
                                  &ferr);
    if (fmt == NULL) {
      mbt_ffmpeg_free_cstr(url, heap_flag);
      mbt_set_err(errbuf, ferr);
      return NULL;
    }
    if (fmt[0] != '\0') {
      fmt_arg = fmt;
    }
  }
  AVFormatContext *ctx = NULL;
  int ret = avformat_alloc_output_context2(&ctx, NULL, fmt_arg, url);
  mbt_ffmpeg_free_cstr(fmt, fheap);
  if (ret < 0 || ctx == NULL) {
    mbt_ffmpeg_free_cstr(url, heap_flag);
    mbt_set_err(errbuf, ret < 0 ? ret : AVERROR(ENOMEM));
    return NULL;
  }
  if (!(ctx->oformat->flags & AVFMT_NOFILE)) {
    ret = avio_open(&ctx->pb, url, AVIO_FLAG_WRITE);
    if (ret < 0) {
      avformat_free_context(ctx);
      mbt_ffmpeg_free_cstr(url, heap_flag);
      mbt_set_err(errbuf, ret);
      return NULL;
    }
  }
  mbt_ffmpeg_free_cstr(url, heap_flag);
  return mbt_wrap_output(ctx, 0);
}

void *mbt_avformat_open_output_path(moonbit_bytes_t path, void *errbuf) {
  return mbt_avformat_open_output_path_fmt(path, NULL, errbuf);
}

void *mbt_avformat_open_output_bytes(moonbit_bytes_t format_name,
                                     void *errbuf) {
  mbt_set_err(errbuf, 0);
  char stack_buf[128];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *fmt = mbt_ffmpeg_path_to_cstr(format_name, stack_buf, sizeof(stack_buf),
                                      &heap_flag, &errnum);
  if (fmt == NULL) {
    mbt_set_err(errbuf, errnum);
    return NULL;
  }
  AVFormatContext *ctx = NULL;
  int ret = avformat_alloc_output_context2(&ctx, NULL, fmt, NULL);
  mbt_ffmpeg_free_cstr(fmt, heap_flag);
  if (ret < 0 || ctx == NULL) {
    mbt_set_err(errbuf, ret < 0 ? ret : AVERROR(ENOMEM));
    return NULL;
  }
  ret = avio_open_dyn_buf(&ctx->pb);
  if (ret < 0) {
    avformat_free_context(ctx);
    mbt_set_err(errbuf, ret);
    return NULL;
  }
  return mbt_wrap_output(ctx, 1);
}

void mbt_avformat_output_close(moonbit_value_t obj) {
  mbt_output_close_inner(mbt_output_handle(obj), 1);
}

int32_t mbt_avformat_output_stream_count(moonbit_value_t obj) {
  AVFormatContext *ctx = mbt_unwrap_output(obj);
  return ctx == NULL ? 0 : (int32_t)ctx->nb_streams;
}

moonbit_bytes_t mbt_avformat_output_format_name(moonbit_value_t obj) {
  AVFormatContext *ctx = mbt_unwrap_output(obj);
  if (ctx == NULL || ctx->oformat == NULL || ctx->oformat->name == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  return mbt_ffmpeg_copy_cstring(ctx->oformat->name);
}

int32_t mbt_avformat_add_stream(moonbit_value_t obj, int32_t codec_id) {
  AVFormatContext *ctx = mbt_unwrap_output(obj);
  if (ctx == NULL) {
    return AVERROR(EINVAL);
  }
  AVStream *st = avformat_new_stream(ctx, NULL);
  if (st == NULL || st->codecpar == NULL) {
    return AVERROR(ENOMEM);
  }
  st->id = (int)(ctx->nb_streams - 1);
  st->codecpar->codec_id = (enum AVCodecID)codec_id;
  st->codecpar->codec_type = avcodec_get_type((enum AVCodecID)codec_id);
  return st->index;
}

int32_t mbt_avformat_copy_parameters(moonbit_value_t dst_obj, int32_t dst_index,
                                     moonbit_value_t src_obj,
                                     int32_t src_index) {
  AVFormatContext *dst = mbt_unwrap_output(dst_obj);
  AVFormatContext *src = mbt_unwrap(src_obj);
  AVStream *dst_st = mbt_out_stream(dst, dst_index);
  AVStream *src_st = mbt_stream(src, src_index);
  if (dst_st == NULL || src_st == NULL || dst_st->codecpar == NULL ||
      src_st->codecpar == NULL) {
    return AVERROR(EINVAL);
  }
  int ret = avcodec_parameters_copy(dst_st->codecpar, src_st->codecpar);
  if (ret < 0) {
    return ret;
  }
  dst_st->time_base = src_st->time_base;
  dst_st->avg_frame_rate = src_st->avg_frame_rate;
  return 0;
}

int32_t mbt_avformat_set_stream_time_base(moonbit_value_t obj, int32_t index,
                                          int64_t num, int64_t den) {
  AVStream *st = mbt_out_stream(mbt_unwrap_output(obj), index);
  if (st == NULL || den == 0) {
    return AVERROR(EINVAL);
  }
  st->time_base.num = (int)num;
  st->time_base.den = (int)den;
  return 0;
}

int32_t mbt_avformat_set_stream_audio(moonbit_value_t obj, int32_t index,
                                      int32_t sample_rate, int32_t channels) {
  AVStream *st = mbt_out_stream(mbt_unwrap_output(obj), index);
  if (st == NULL || st->codecpar == NULL || sample_rate <= 0 || channels <= 0) {
    return AVERROR(EINVAL);
  }
  st->codecpar->sample_rate = sample_rate;
  av_channel_layout_default(&st->codecpar->ch_layout, channels);
  st->time_base.num = 1;
  st->time_base.den = sample_rate;
  if (st->codecpar->codec_id == AV_CODEC_ID_PCM_S16LE) {
    st->codecpar->format = AV_SAMPLE_FMT_S16;
    st->codecpar->bits_per_coded_sample = 16;
    st->codecpar->block_align = channels * 2;
  }
  return 0;
}

int32_t mbt_avformat_set_stream_video(moonbit_value_t obj, int32_t index,
                                      int32_t codec_id, int32_t width,
                                      int32_t height, int32_t pix_fmt,
                                      int32_t time_base_num,
                                      int32_t time_base_den, int64_t bit_rate) {
  AVStream *st = mbt_out_stream(mbt_unwrap_output(obj), index);
  if (st == NULL || st->codecpar == NULL || width <= 0 || height <= 0 ||
      time_base_num <= 0 || time_base_den <= 0 || bit_rate < 0) {
    return AVERROR(EINVAL);
  }
  if (codec_id > 0) {
    st->codecpar->codec_id = (enum AVCodecID)codec_id;
  }
  st->codecpar->codec_type = AVMEDIA_TYPE_VIDEO;
  st->codecpar->width = width;
  st->codecpar->height = height;
  st->codecpar->format = pix_fmt;
  if (bit_rate > 0) {
    st->codecpar->bit_rate = bit_rate;
  }
  st->time_base.num = time_base_num;
  st->time_base.den = time_base_den;
  st->avg_frame_rate.num = time_base_den;
  st->avg_frame_rate.den = time_base_num;
  st->r_frame_rate = st->avg_frame_rate;
  mbt_assign_codec_tag(mbt_unwrap_output(obj), st);
  return 0;
}

int32_t mbt_avformat_set_stream_extradata(moonbit_value_t obj, int32_t index,
                                          moonbit_bytes_t data) {
  AVStream *st = mbt_out_stream(mbt_unwrap_output(obj), index);
  size_t n;
  uint8_t *buf;
  if (st == NULL || st->codecpar == NULL) {
    return AVERROR(EINVAL);
  }
  n = mbt_ffmpeg_bytes_len(data);
  av_freep(&st->codecpar->extradata);
  st->codecpar->extradata_size = 0;
  if (n == 0) {
    return 0;
  }
  buf = (uint8_t *)av_mallocz(n + AV_INPUT_BUFFER_PADDING_SIZE);
  if (buf == NULL) {
    return AVERROR(ENOMEM);
  }
  memcpy(buf, mbt_ffmpeg_bytes_ptr(data), n);
  st->codecpar->extradata = buf;
  st->codecpar->extradata_size = (int)n;
  return 0;
}

int32_t mbt_avformat_copy_codec_parameters(moonbit_value_t obj, int32_t index,
                                           void *raw_par) {
  AVStream *st = mbt_out_stream(mbt_unwrap_output(obj), index);
  AVCodecParameters *par = (AVCodecParameters *)raw_par;
  if (st == NULL || st->codecpar == NULL || par == NULL) {
    return AVERROR(EINVAL);
  }
  int ret = avcodec_parameters_copy(st->codecpar, par);
  if (ret < 0) {
    return ret;
  }
  mbt_assign_codec_tag(mbt_unwrap_output(obj), st);
  return 0;
}

int32_t mbt_avformat_output_stream_width(moonbit_value_t obj, int32_t index) {
  AVStream *st = mbt_out_stream(mbt_unwrap_output(obj), index);
  if (st == NULL || st->codecpar == NULL) {
    return 0;
  }
  return st->codecpar->width;
}

int32_t mbt_avformat_output_stream_height(moonbit_value_t obj, int32_t index) {
  AVStream *st = mbt_out_stream(mbt_unwrap_output(obj), index);
  if (st == NULL || st->codecpar == NULL) {
    return 0;
  }
  return st->codecpar->height;
}

int64_t mbt_avformat_output_stream_time_base_num(moonbit_value_t obj,
                                                 int32_t index) {
  AVStream *st = mbt_out_stream(mbt_unwrap_output(obj), index);
  return st == NULL ? 0 : (int64_t)st->time_base.num;
}

int64_t mbt_avformat_output_stream_time_base_den(moonbit_value_t obj,
                                                 int32_t index) {
  AVStream *st = mbt_out_stream(mbt_unwrap_output(obj), index);
  return st == NULL ? 0 : (int64_t)st->time_base.den;
}

int32_t mbt_avformat_write_header(moonbit_value_t obj) {
  mbt_output_context_t *h = mbt_output_handle(obj);
  if (h == NULL || h->ctx == NULL) {
    return AVERROR(EINVAL);
  }
  if (h->header_written) {
    return 0;
  }
  int ret = avformat_write_header(h->ctx, NULL);
  if (ret >= 0) {
    h->header_written = 1;
  }
  return ret;
}

int32_t mbt_avformat_write_packet(moonbit_value_t obj, void *raw_pkt) {
  mbt_output_context_t *h = mbt_output_handle(obj);
  if (h == NULL || h->ctx == NULL || raw_pkt == NULL || !h->header_written ||
      h->trailer_written) {
    return AVERROR(EINVAL);
  }
  return av_write_frame(h->ctx, (AVPacket *)raw_pkt);
}

int32_t mbt_avformat_interleaved_write_frame(moonbit_value_t obj,
                                             void *raw_pkt) {
  mbt_output_context_t *h = mbt_output_handle(obj);
  if (h == NULL || h->ctx == NULL || raw_pkt == NULL || !h->header_written ||
      h->trailer_written) {
    return AVERROR(EINVAL);
  }
  /* av_interleaved_write_frame unrefs the packet; clone so the caller
   * retains ownership of the MoonBit Packet handle. */
  AVPacket *dup = av_packet_clone((AVPacket *)raw_pkt);
  if (dup == NULL) {
    return AVERROR(ENOMEM);
  }
  int ret = av_interleaved_write_frame(h->ctx, dup);
  av_packet_free(&dup);
  return ret;
}

int32_t mbt_avformat_write_trailer(moonbit_value_t obj) {
  mbt_output_context_t *h = mbt_output_handle(obj);
  if (h == NULL || h->ctx == NULL) {
    return AVERROR(EINVAL);
  }
  if (!h->header_written) {
    return AVERROR(EINVAL);
  }
  if (h->trailer_written) {
    return 0;
  }
  int ret = av_write_trailer(h->ctx);
  if (ret >= 0) {
    h->trailer_written = 1;
  }
  return ret;
}

moonbit_bytes_t mbt_avformat_output_finalize(moonbit_value_t obj,
                                             void *errbuf) {
  mbt_set_err(errbuf, 0);
  mbt_output_context_t *h = mbt_output_handle(obj);
  if (h == NULL || h->ctx == NULL) {
    mbt_set_err(errbuf, AVERROR(EINVAL));
    return moonbit_make_bytes_raw(0);
  }
  AVFormatContext *ctx = h->ctx;
  if (h->header_written && !h->trailer_written) {
    int ret = av_write_trailer(ctx);
    if (ret < 0) {
      mbt_set_err(errbuf, ret);
      mbt_output_close_inner(h, 0);
      return moonbit_make_bytes_raw(0);
    }
    h->trailer_written = 1;
  }
  moonbit_bytes_t out;
  if (h->is_memory && ctx->pb != NULL) {
    uint8_t *buf = NULL;
    int size = avio_close_dyn_buf(ctx->pb, &buf);
    ctx->pb = NULL;
    if (size < 0) {
      av_free(buf);
      avformat_free_context(ctx);
      h->ctx = NULL;
      mbt_set_err(errbuf, size);
      return moonbit_make_bytes_raw(0);
    }
    out = moonbit_make_bytes_raw(size);
    if (size > 0 && buf != NULL && out != NULL) {
      memcpy(out, buf, (size_t)size);
    }
    av_free(buf);
  } else if (h->is_custom_io) {
    if (ctx->pb != NULL) {
      avio_flush(ctx->pb);
      av_freep(&ctx->pb->buffer);
      avio_context_free(&ctx->pb);
    }
    if (h->custom_io != NULL) {
      av_free(h->custom_io);
      h->custom_io = NULL;
    }
    h->custom_io_id = 0;
    out = moonbit_make_bytes_raw(0);
  } else {
    if (ctx->pb != NULL && ctx->oformat != NULL &&
        !(ctx->oformat->flags & AVFMT_NOFILE)) {
      avio_closep(&ctx->pb);
    }
    out = moonbit_make_bytes_raw(0);
  }
  avformat_free_context(ctx);
  h->ctx = NULL;
  return out == NULL ? moonbit_make_bytes_raw(0) : out;
}

/* ------------------------------------------------------------------ */
/* Metadata (AVDictionary tags) for mux output and demux input         */
/* ------------------------------------------------------------------ */

static int32_t mbt_dict_set_kv(AVDictionary **dict, moonbit_bytes_t key,
                               moonbit_bytes_t value) {
  char kstack[256];
  char vstack[512];
  int kheap = 0;
  int vheap = 0;
  int32_t errnum = 0;
  char *k = mbt_ffmpeg_path_to_cstr(key, kstack, sizeof(kstack), &kheap, &errnum);
  if (k == NULL) {
    return errnum;
  }
  char *v = mbt_ffmpeg_path_to_cstr(value, vstack, sizeof(vstack), &vheap, &errnum);
  if (v == NULL) {
    mbt_ffmpeg_free_cstr(k, kheap);
    return errnum;
  }
  int32_t ret = av_dict_set(dict, k, v, 0);
  mbt_ffmpeg_free_cstr(k, kheap);
  mbt_ffmpeg_free_cstr(v, vheap);
  return ret;
}

int32_t mbt_avformat_output_set_metadata(moonbit_value_t obj,
                                         moonbit_bytes_t key,
                                         moonbit_bytes_t value) {
  mbt_output_context_t *h = mbt_output_handle(obj);
  if (h == NULL || h->ctx == NULL) {
    return AVERROR(EINVAL);
  }
  return mbt_dict_set_kv(&h->ctx->metadata, key, value);
}

int32_t mbt_avformat_output_set_stream_metadata(moonbit_value_t obj,
                                                int32_t index,
                                                moonbit_bytes_t key,
                                                moonbit_bytes_t value) {
  AVStream *st = mbt_out_stream(mbt_unwrap_output(obj), index);
  if (st == NULL) {
    return AVERROR(EINVAL);
  }
  return mbt_dict_set_kv(&st->metadata, key, value);
}

int32_t mbt_avformat_metadata_count(moonbit_value_t obj) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL || ctx->metadata == NULL) {
    return 0;
  }
  return av_dict_count(ctx->metadata);
}

moonbit_bytes_t mbt_avformat_metadata_key(moonbit_value_t obj, int32_t n) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  const AVDictionaryEntry *e =
      ctx == NULL ? NULL : mbt_dict_nth(ctx->metadata, n);
  return mbt_ffmpeg_copy_cstring(e == NULL ? "" : e->key);
}

moonbit_bytes_t mbt_avformat_metadata_value(moonbit_value_t obj, int32_t n) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  const AVDictionaryEntry *e =
      ctx == NULL ? NULL : mbt_dict_nth(ctx->metadata, n);
  return mbt_ffmpeg_copy_cstring(e == NULL || e->value == NULL ? "" : e->value);
}

moonbit_bytes_t mbt_avformat_metadata_get(moonbit_value_t obj,
                                          moonbit_bytes_t key,
                                          void *foundbuf) {
  mbt_set_err(foundbuf, 0);
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL || ctx->metadata == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  char kstack[256];
  int kheap = 0;
  int32_t errnum = 0;
  char *k = mbt_ffmpeg_path_to_cstr(key, kstack, sizeof(kstack), &kheap, &errnum);
  if (k == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  const AVDictionaryEntry *entry = av_dict_get(ctx->metadata, k, NULL, 0);
  mbt_ffmpeg_free_cstr(k, kheap);
  if (entry == NULL || entry->value == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  mbt_set_err(foundbuf, 1);
  return mbt_ffmpeg_copy_cstring(entry->value);
}

/* ------------------------------------------------------------------ */
/* Chapters (AVChapter read + write)                                   */
/* ------------------------------------------------------------------ */

static AVChapter *mbt_chapter(AVFormatContext *ctx, int32_t index) {
  if (ctx == NULL || index < 0 || (unsigned)index >= ctx->nb_chapters ||
      ctx->chapters == NULL) {
    return NULL;
  }
  return ctx->chapters[index];
}

int32_t mbt_avformat_chapter_count(moonbit_value_t obj) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  return ctx == NULL ? 0 : (int32_t)ctx->nb_chapters;
}

int64_t mbt_avformat_chapter_id(moonbit_value_t obj, int32_t index) {
  AVChapter *ch = mbt_chapter(mbt_unwrap(obj), index);
  return ch == NULL ? 0 : (int64_t)ch->id;
}

int32_t mbt_avformat_chapter_tb_num(moonbit_value_t obj, int32_t index) {
  AVChapter *ch = mbt_chapter(mbt_unwrap(obj), index);
  return ch == NULL ? 0 : ch->time_base.num;
}

int32_t mbt_avformat_chapter_tb_den(moonbit_value_t obj, int32_t index) {
  AVChapter *ch = mbt_chapter(mbt_unwrap(obj), index);
  return ch == NULL ? 1 : ch->time_base.den;
}

int64_t mbt_avformat_chapter_start(moonbit_value_t obj, int32_t index) {
  AVChapter *ch = mbt_chapter(mbt_unwrap(obj), index);
  return ch == NULL ? 0 : ch->start;
}

int64_t mbt_avformat_chapter_end(moonbit_value_t obj, int32_t index) {
  AVChapter *ch = mbt_chapter(mbt_unwrap(obj), index);
  return ch == NULL ? 0 : ch->end;
}

int32_t mbt_avformat_chapter_metadata_count(moonbit_value_t obj, int32_t index) {
  AVChapter *ch = mbt_chapter(mbt_unwrap(obj), index);
  return (ch == NULL || ch->metadata == NULL) ? 0 : av_dict_count(ch->metadata);
}

moonbit_bytes_t mbt_avformat_chapter_metadata_key(moonbit_value_t obj,
                                                  int32_t index, int32_t n) {
  AVChapter *ch = mbt_chapter(mbt_unwrap(obj), index);
  const AVDictionaryEntry *e = ch == NULL ? NULL : mbt_dict_nth(ch->metadata, n);
  return mbt_ffmpeg_copy_cstring(e == NULL ? "" : e->key);
}

moonbit_bytes_t mbt_avformat_chapter_metadata_value(moonbit_value_t obj,
                                                    int32_t index, int32_t n) {
  AVChapter *ch = mbt_chapter(mbt_unwrap(obj), index);
  const AVDictionaryEntry *e = ch == NULL ? NULL : mbt_dict_nth(ch->metadata, n);
  return mbt_ffmpeg_copy_cstring(e == NULL || e->value == NULL ? "" : e->value);
}

int32_t mbt_avformat_output_add_chapter(moonbit_value_t obj, int64_t id,
                                        int32_t tb_num, int32_t tb_den,
                                        int64_t start, int64_t end,
                                        moonbit_bytes_t title) {
  mbt_output_context_t *h = mbt_output_handle(obj);
  AVChapter **chapters;
  AVChapter *ch;
  if (h == NULL || h->ctx == NULL || h->header_written || tb_num <= 0 ||
      tb_den <= 0) {
    return AVERROR(EINVAL);
  }
  chapters = (AVChapter **)av_realloc_array(
      h->ctx->chapters, h->ctx->nb_chapters + 1, sizeof(*chapters));
  if (chapters == NULL) {
    return AVERROR(ENOMEM);
  }
  h->ctx->chapters = chapters;
  ch = (AVChapter *)av_mallocz(sizeof(AVChapter));
  if (ch == NULL) {
    return AVERROR(ENOMEM);
  }
  ch->id = id;
  ch->time_base.num = tb_num;
  ch->time_base.den = tb_den;
  ch->start = start;
  ch->end = end;
  if (mbt_ffmpeg_bytes_len(title) > 0) {
    char tstack[256];
    int theap = 0;
    int32_t terr = 0;
    char *t = mbt_ffmpeg_path_to_cstr(title, tstack, sizeof(tstack), &theap, &terr);
    if (t == NULL) {
      av_free(ch);
      return terr == 0 ? AVERROR(EINVAL) : terr;
    }
    int rc = av_dict_set(&ch->metadata, "title", t, 0);
    mbt_ffmpeg_free_cstr(t, theap);
    if (rc < 0) {
      av_dict_free(&ch->metadata);
      av_free(ch);
      return rc;
    }
  }
  h->ctx->chapters[h->ctx->nb_chapters++] = ch;
  return 0;
}


/* ------------------------------------------------------------------ */
/* Streaming Custom AVIOContext callbacks (via MoonBit FuncRef table)  */
/* ------------------------------------------------------------------ */

typedef moonbit_bytes_t (*mbt_io_read_fn)(int32_t io_id, int32_t max_bytes);
typedef int32_t (*mbt_io_write_fn)(int32_t io_id, moonbit_bytes_t chunk);
typedef int64_t (*mbt_io_seek_fn)(int32_t io_id, int64_t offset, int32_t whence);

static mbt_io_read_fn g_io_read_cb = NULL;
static mbt_io_write_fn g_io_write_cb = NULL;
static mbt_io_seek_fn g_io_seek_cb = NULL;

typedef struct {
  int32_t io_id;
  int has_seek;
} mbt_custom_avio_t;

void mbt_avformat_register_io_callbacks(void *read_fn, void *write_fn,
                                        void *seek_fn) {
  g_io_read_cb = (mbt_io_read_fn)read_fn;
  g_io_write_cb = (mbt_io_write_fn)write_fn;
  g_io_seek_cb = (mbt_io_seek_fn)seek_fn;
}

static int mbt_custom_read(void *opaque, uint8_t *buf, int buf_size) {
  mbt_custom_avio_t *c = (mbt_custom_avio_t *)opaque;
  if (c == NULL || buf == NULL || buf_size <= 0 || g_io_read_cb == NULL) {
    return AVERROR(EINVAL);
  }
  moonbit_bytes_t b = g_io_read_cb(c->io_id, (int32_t)buf_size);
  if (b == NULL) {
    return AVERROR_EOF;
  }
  size_t len = mbt_ffmpeg_bytes_len(b);
  if (len == 0) {
    moonbit_decref(b);
    return AVERROR_EOF;
  }
  int n = len < (size_t)buf_size ? (int)len : buf_size;
  memcpy(buf, mbt_ffmpeg_bytes_ptr(b), (size_t)n);
  moonbit_decref(b);
  return n;
}

#if LIBAVFORMAT_VERSION_MAJOR >= 61
static int mbt_custom_write(void *opaque, const uint8_t *buf, int buf_size) {
#else
static int mbt_custom_write(void *opaque, uint8_t *buf, int buf_size) {
#endif
  mbt_custom_avio_t *c = (mbt_custom_avio_t *)opaque;
  if (c == NULL || buf == NULL || buf_size < 0 || g_io_write_cb == NULL) {
    return AVERROR(EINVAL);
  }
  moonbit_bytes_t b = moonbit_make_bytes_raw((int32_t)buf_size);
  if (buf_size > 0) {
    memcpy(b, buf, (size_t)buf_size);
  }
  int32_t rc = g_io_write_cb(c->io_id, b);
  return (int)rc;
}

static int64_t mbt_custom_seek(void *opaque, int64_t offset, int whence) {
  mbt_custom_avio_t *c = (mbt_custom_avio_t *)opaque;
  if (c == NULL || !c->has_seek || g_io_seek_cb == NULL) {
    return AVERROR(ENOSYS);
  }
  return g_io_seek_cb(c->io_id, offset, (int32_t)whence);
}

void *mbt_avformat_open_custom_io(int32_t io_id, int32_t has_seek,
                                  moonbit_bytes_t format_name,
                                  int32_t buffer_size, void *errbuf) {
  mbt_set_err(errbuf, 0);
  if (io_id <= 0 || buffer_size <= 0 || g_io_read_cb == NULL) {
    mbt_set_err(errbuf, AVERROR(EINVAL));
    return NULL;
  }
  mbt_custom_avio_t *cio = (mbt_custom_avio_t *)av_mallocz(sizeof(*cio));
  if (cio == NULL) {
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }
  cio->io_id = io_id;
  cio->has_seek = has_seek ? 1 : 0;
  uint8_t *avio_buf = (uint8_t *)av_malloc((size_t)buffer_size);
  if (avio_buf == NULL) {
    av_free(cio);
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }
  AVIOContext *avio = avio_alloc_context(
      avio_buf, buffer_size, 0, cio, mbt_custom_read, NULL,
      cio->has_seek ? mbt_custom_seek : NULL);
  if (avio == NULL) {
    av_free(avio_buf);
    av_free(cio);
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }
  if (!cio->has_seek) {
    avio->seekable = 0;
  }
  AVFormatContext *ctx = avformat_alloc_context();
  if (ctx == NULL) {
    av_freep(&avio->buffer);
    avio_context_free(&avio);
    av_free(cio);
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }
  ctx->pb = avio;
  ctx->flags |= AVFMT_FLAG_CUSTOM_IO;
  const AVInputFormat *ifmt = NULL;
  if (mbt_ffmpeg_bytes_len(format_name) > 0) {
    char fstack[128];
    int fheap = 0;
    int32_t ferr = 0;
    char *fname = mbt_ffmpeg_path_to_cstr(format_name, fstack, sizeof(fstack),
                                          &fheap, &ferr);
    if (fname != NULL && fname[0] != 0) {
      ifmt = av_find_input_format(fname);
    }
    mbt_ffmpeg_free_cstr(fname, fheap);
  }
  int ret = avformat_open_input(&ctx, NULL, ifmt, NULL);
  if (ret < 0) {
    av_freep(&avio->buffer);
    avio_context_free(&avio);
    av_free(cio);
    mbt_set_err(errbuf, ret);
    return NULL;
  }
  ret = avformat_find_stream_info(ctx, NULL);
  if (ret < 0) {
    ctx->pb = NULL;
    avformat_close_input(&ctx);
    av_freep(&avio->buffer);
    avio_context_free(&avio);
    av_free(cio);
    mbt_set_err(errbuf, ret);
    return NULL;
  }
  moonbit_value_t wrapped = mbt_wrap_format_context(ctx, avio, NULL);
  mbt_format_context_t *h = (mbt_format_context_t *)wrapped;
  h->custom_io = cio;
  h->custom_io_id = io_id;
  return wrapped;
}

int32_t mbt_avformat_custom_io_id(moonbit_value_t obj) {
  mbt_format_context_t *h = (mbt_format_context_t *)obj;
  return h == NULL ? 0 : h->custom_io_id;
}

void *mbt_avformat_open_output_custom_io(moonbit_bytes_t format_name,
                                         int32_t io_id, int32_t has_seek,
                                         int32_t buffer_size, void *errbuf) {
  mbt_set_err(errbuf, 0);
  if (io_id <= 0 || buffer_size <= 0 || g_io_write_cb == NULL ||
      mbt_ffmpeg_bytes_len(format_name) == 0) {
    mbt_set_err(errbuf, AVERROR(EINVAL));
    return NULL;
  }
  char stack_buf[128];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *fmt = mbt_ffmpeg_path_to_cstr(format_name, stack_buf, sizeof(stack_buf),
                                      &heap_flag, &errnum);
  if (fmt == NULL) {
    mbt_set_err(errbuf, errnum == 0 ? AVERROR(EINVAL) : errnum);
    return NULL;
  }
  AVFormatContext *ctx = NULL;
  int ret = avformat_alloc_output_context2(&ctx, NULL, fmt, NULL);
  mbt_ffmpeg_free_cstr(fmt, heap_flag);
  if (ret < 0 || ctx == NULL) {
    mbt_set_err(errbuf, ret < 0 ? ret : AVERROR(ENOMEM));
    return NULL;
  }
  mbt_custom_avio_t *cio = (mbt_custom_avio_t *)av_mallocz(sizeof(*cio));
  if (cio == NULL) {
    avformat_free_context(ctx);
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }
  cio->io_id = io_id;
  cio->has_seek = has_seek ? 1 : 0;
  uint8_t *avio_buf = (uint8_t *)av_malloc((size_t)buffer_size);
  if (avio_buf == NULL) {
    av_free(cio);
    avformat_free_context(ctx);
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }
  AVIOContext *avio = avio_alloc_context(
      avio_buf, buffer_size, 1, cio, NULL, mbt_custom_write,
      cio->has_seek ? mbt_custom_seek : NULL);
  if (avio == NULL) {
    av_free(avio_buf);
    av_free(cio);
    avformat_free_context(ctx);
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }
  if (!cio->has_seek) {
    avio->seekable = 0;
  }
  ctx->pb = avio;
  ctx->flags |= AVFMT_FLAG_CUSTOM_IO;
  moonbit_value_t wrapped = mbt_wrap_output(ctx, 0);
  mbt_output_context_t *h = (mbt_output_context_t *)wrapped;
  h->is_custom_io = 1;
  h->custom_io_id = io_id;
  h->custom_io = cio;
  return wrapped;
}

int32_t mbt_avformat_output_custom_io_id(moonbit_value_t obj) {
  mbt_output_context_t *h = mbt_output_handle(obj);
  return h == NULL ? 0 : h->custom_io_id;
}
