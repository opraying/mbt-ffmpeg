/*
 * mbt_ffmpeg_wasm.c: Emscripten C-ABI bridge for opraying/ffmpeg (--target js).
 *
 * Compiled with scripts/build-ffmpeg.sh wasm against LGPL libav*.a to produce
 * vendor/wasm/mbt_ffmpeg.mjs + vendor/wasm/mbt_ffmpeg.wasm.
 *
 * Loaded at runtime by wasm/bridge.mjs, which registers globalThis.__mbt_ffmpeg_wasm
 * consumed by FfmpegRuntime/runtime_js.mbt and each package's *_js.mbt backend.
 *
 * Handles are integer table slots (never raw pointers in the JS ABI). Close is
 * idempotent; mbt_wasm_handles_reset frees every live slot.
 *
 * Compatible with FFmpeg 6.1–9.1 headers. Pointer/string arguments from JS are
 * offsets into Wasm linear memory (Emscripten); the same signatures compile
 * with host `cc` against system libav*.
 */

#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef __EMSCRIPTEN__
#include <emscripten/emscripten.h>
#else
#define EMSCRIPTEN_KEEPALIVE
#endif

/* FFmpeg headers emit deprecation notes that vary 6.1→9.1; keep -Werror clean. */
#if defined(__GNUC__)
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wdeprecated-declarations"
#endif

#include <libavcodec/avcodec.h>
#include <libavcodec/bsf.h>
#include <libavcodec/packet.h>
#include <libavfilter/avfilter.h>
#include <libavfilter/buffersink.h>
#include <libavfilter/buffersrc.h>
#include <libavformat/avformat.h>
#include <libavformat/avio.h>
#include <libavutil/avutil.h>
#include <libavutil/common.h>
#include <libavutil/channel_layout.h>
#include <libavutil/dict.h>
#include <libavutil/error.h>
#include <libavutil/frame.h>
#include <libavutil/hwcontext.h>
#include <libavutil/imgutils.h>
#include <libavutil/mem.h>
#include <libavutil/pixdesc.h>
#include <libavutil/pixfmt.h>
#include <libavutil/rational.h>
#include <libavutil/samplefmt.h>
#include <libavutil/time.h>
#include <libswresample/swresample.h>
#include <libswscale/swscale.h>
/*
 * libavdevice is first-class (AvDevice) but some LGPL slices historically
 * passed `--disable-avdevice`. Guard the include so host `cc -Werror` and
 * Emscripten both stay clean when the header is absent; exports still
 * exist as no-op stubs in that case.
 */
#if defined(__has_include)
#if __has_include(<libavdevice/avdevice.h>)
#include <libavdevice/avdevice.h>
#define MBT_HAVE_AVDEVICE 1
#endif
#endif
#ifndef MBT_HAVE_AVDEVICE
#define MBT_HAVE_AVDEVICE 0
#endif

#if defined(__GNUC__)
#pragma GCC diagnostic pop
#endif

#ifndef AVSEEK_SIZE
#define AVSEEK_SIZE 0x10000
#endif

#define MBT_STR_CAP 1024
#define MBT_HT_MAX 65536

typedef enum {
  MBT_KIND_NONE = 0,
  MBT_KIND_FRAME,
  MBT_KIND_PACKET,
  MBT_KIND_CODEC,
  MBT_KIND_FMT_IN,
  MBT_KIND_FMT_OUT,
  MBT_KIND_SWS,
  MBT_KIND_SWR,
  MBT_KIND_FILTER,
  MBT_KIND_BSF,
  MBT_KIND_HWDEVICE,
  MBT_KIND_HWFRAMES
} mbt_kind;

typedef struct {
  uint8_t *data;
  int64_t size;
  int64_t pos;
} mbt_mem_avio_t;

typedef struct {
  mbt_kind kind;
  union {
    AVFrame *frame;
    AVPacket *pkt;
    struct {
      AVCodecContext *ctx;
      const AVCodec *codec;
      int opened;
      int encoder;
    } codec;
    struct {
      AVFormatContext *ctx;
      AVIOContext *avio;
      mbt_mem_avio_t *mem;
      void *custom_io;
      int64_t timeout_us;
      int64_t start_us;
    } fmt_in;
    struct {
      AVFormatContext *ctx;
      int is_memory;
      int is_custom_io;
      void *custom_io;
      int header_written;
      int trailer_written;
    } fmt_out;
    struct {
      struct SwsContext *ctx;
      int src_w;
      int src_h;
      int src_fmt;
      int dst_w;
      int dst_h;
      int dst_fmt;
      int flags;
    } sws;
    struct {
      SwrContext *ctx;
      uint64_t in_layout;
      uint64_t out_layout;
      int32_t in_fmt;
      int32_t out_fmt;
      int32_t in_rate;
      int32_t out_rate;
    } swr;
    struct {
      AVFilterGraph *graph;
    } filter;
    struct {
      AVBSFContext *ctx;
    } bsf;
    struct {
      AVBufferRef *ref;
    } hwdevice;
    struct {
      AVBufferRef *ref;
    } hwframes;
  } u;
} mbt_slot;

static mbt_slot *g_slots = NULL;
static int32_t g_cap = 0;
static int32_t g_last_handle = 0;
static int64_t g_last_i64 = 0;
static char g_str[MBT_STR_CAP];
static uint8_t *g_blob = NULL;
static int32_t g_blob_len = 0;

static int64_t mbt_join_i64(int32_t lo, int32_t hi) {
  return (int64_t)((uint64_t)(uint32_t)lo | ((uint64_t)(uint32_t)hi << 32));
}

static void mbt_store_i64(int64_t v) { g_last_i64 = v; }

static const char *mbt_store_str(const char *s) {
  if (s == NULL) {
    g_str[0] = '\0';
    return g_str;
  }
  size_t n = strlen(s);
  if (n >= MBT_STR_CAP) {
    n = MBT_STR_CAP - 1;
  }
  memcpy(g_str, s, n);
  g_str[n] = '\0';
  return g_str;
}

static void mbt_blob_clear(void) {
  av_free(g_blob);
  g_blob = NULL;
  g_blob_len = 0;
}

static void mbt_blob_take(uint8_t *p, int32_t n) {
  mbt_blob_clear();
  g_blob = p;
  g_blob_len = n < 0 ? 0 : n;
}

static int mbt_copy_cstr(char *dst, size_t cap, const char *src, int32_t len) {
  if (dst == NULL || cap == 0) {
    return AVERROR(EINVAL);
  }
  if (src == NULL || len < 0 || (size_t)len >= cap) {
    dst[0] = '\0';
    return AVERROR(EINVAL);
  }
  if (len > 0) {
    memcpy(dst, src, (size_t)len);
  }
  dst[len] = '\0';
  return 0;
}

static int32_t mbt_ht_alloc(mbt_kind kind) {
  int32_t i;
  for (i = 1; i < g_cap; i++) {
    if (g_slots[i].kind == MBT_KIND_NONE) {
      memset(&g_slots[i], 0, sizeof(g_slots[i]));
      g_slots[i].kind = kind;
      return i;
    }
  }
  {
    int32_t old = g_cap;
    int32_t ncap = old == 0 ? 32 : old * 2;
    mbt_slot *nslots;
    int32_t id;
    if (ncap > MBT_HT_MAX) {
      return 0;
    }
    nslots = (mbt_slot *)realloc(g_slots, (size_t)ncap * sizeof(mbt_slot));
    if (nslots == NULL) {
      return 0;
    }
    memset(nslots + old, 0, (size_t)(ncap - old) * sizeof(mbt_slot));
    g_slots = nslots;
    g_cap = ncap;
    id = old == 0 ? 1 : old;
    memset(&g_slots[id], 0, sizeof(g_slots[id]));
    g_slots[id].kind = kind;
    return id;
  }
}

static mbt_slot *mbt_ht_get(int32_t id, mbt_kind kind) {
  if (id <= 0 || id >= g_cap || g_slots == NULL) {
    return NULL;
  }
  if (g_slots[id].kind != kind) {
    return NULL;
  }
  return &g_slots[id];
}

static void mbt_free_mem_avio(AVIOContext *avio, mbt_mem_avio_t *mem) {
  if (avio != NULL) {
    /* avio_context_free already av_freep's the internal buffer. */
    avio_context_free(&avio);
  }
  if (mem != NULL) {
    av_free(mem->data);
    av_free(mem);
  }
}

static void mbt_fmt_in_close(mbt_slot *s) {
  if (s->u.fmt_in.ctx != NULL) {
    if (s->u.fmt_in.avio != NULL && s->u.fmt_in.ctx->pb == s->u.fmt_in.avio) {
      s->u.fmt_in.ctx->pb = NULL;
    }
    avformat_close_input(&s->u.fmt_in.ctx);
    s->u.fmt_in.ctx = NULL;
  }
  mbt_free_mem_avio(s->u.fmt_in.avio, s->u.fmt_in.mem);
  s->u.fmt_in.avio = NULL;
  s->u.fmt_in.mem = NULL;
  if (s->u.fmt_in.custom_io != NULL) {
    av_free(s->u.fmt_in.custom_io);
    s->u.fmt_in.custom_io = NULL;
  }
}

static void mbt_fmt_out_close(mbt_slot *s, int write_trailer) {
  AVFormatContext *ctx = s->u.fmt_out.ctx;
  if (ctx == NULL) {
    return;
  }
  if (write_trailer && s->u.fmt_out.header_written &&
      !s->u.fmt_out.trailer_written) {
    av_write_trailer(ctx);
    s->u.fmt_out.trailer_written = 1;
  }
  if (s->u.fmt_out.is_memory) {
    if (ctx->pb != NULL) {
      uint8_t *buf = NULL;
      avio_close_dyn_buf(ctx->pb, &buf);
      ctx->pb = NULL;
      av_free(buf);
    }
  } else if (s->u.fmt_out.is_custom_io) {
    if (ctx->pb != NULL) {
      if (write_trailer) {
        avio_flush(ctx->pb);
      }
      av_freep(&ctx->pb->buffer);
      avio_context_free(&ctx->pb);
    }
    if (s->u.fmt_out.custom_io != NULL) {
      av_free(s->u.fmt_out.custom_io);
      s->u.fmt_out.custom_io = NULL;
    }
  } else if (ctx->pb != NULL && ctx->oformat != NULL &&
             !(ctx->oformat->flags & AVFMT_NOFILE)) {
    avio_closep(&ctx->pb);
  }
  avformat_free_context(ctx);
  s->u.fmt_out.ctx = NULL;
}

static void mbt_slot_close(mbt_slot *s) {
  if (s == NULL) {
    return;
  }
  switch (s->kind) {
  case MBT_KIND_FRAME:
    if (s->u.frame != NULL) {
      av_frame_free(&s->u.frame);
    }
    break;
  case MBT_KIND_PACKET:
    if (s->u.pkt != NULL) {
      av_packet_free(&s->u.pkt);
    }
    break;
  case MBT_KIND_CODEC:
    if (s->u.codec.ctx != NULL) {
      avcodec_free_context(&s->u.codec.ctx);
    }
    s->u.codec.codec = NULL;
    s->u.codec.opened = 0;
    break;
  case MBT_KIND_FMT_IN:
    mbt_fmt_in_close(s);
    break;
  case MBT_KIND_FMT_OUT:
    mbt_fmt_out_close(s, 1);
    break;
  case MBT_KIND_SWS:
    if (s->u.sws.ctx != NULL) {
      sws_freeContext(s->u.sws.ctx);
      s->u.sws.ctx = NULL;
    }
    break;
  case MBT_KIND_SWR:
    if (s->u.swr.ctx != NULL) {
      swr_free(&s->u.swr.ctx);
    }
    break;
  case MBT_KIND_FILTER:
    if (s->u.filter.graph != NULL) {
      avfilter_graph_free(&s->u.filter.graph);
      s->u.filter.graph = NULL;
    }
    break;
  case MBT_KIND_BSF:
    if (s->u.bsf.ctx != NULL) {
      av_bsf_free(&s->u.bsf.ctx);
      s->u.bsf.ctx = NULL;
    }
    break;
  case MBT_KIND_HWDEVICE:
    if (s->u.hwdevice.ref != NULL) {
      av_buffer_unref(&s->u.hwdevice.ref);
      s->u.hwdevice.ref = NULL;
    }
    break;
  case MBT_KIND_HWFRAMES:
    if (s->u.hwframes.ref != NULL) {
      av_buffer_unref(&s->u.hwframes.ref);
      s->u.hwframes.ref = NULL;
    }
    break;
  case MBT_KIND_NONE:
  default:
    break;
  }
  memset(s, 0, sizeof(*s));
}

static AVStream *mbt_stream(AVFormatContext *ctx, int32_t index) {
  if (ctx == NULL || index < 0 || (unsigned)index >= ctx->nb_streams ||
      ctx->streams[index] == NULL) {
    return NULL;
  }
  return ctx->streams[index];
}

static int mbt_wasm_interrupt_cb(void *opaque) {
  int32_t id = (int32_t)(intptr_t)opaque;
  mbt_slot *s = mbt_ht_get(id, MBT_KIND_FMT_IN);
  if (s == NULL || s->u.fmt_in.timeout_us <= 0) {
    return 0;
  }
  return av_gettime_relative() - s->u.fmt_in.start_us > s->u.fmt_in.timeout_us;
}

static void mbt_wasm_arm_interrupt(mbt_slot *s) {
  if (s != NULL && s->u.fmt_in.timeout_us > 0) {
    s->u.fmt_in.start_us = av_gettime_relative();
  }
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

static int32_t mbt_frame_plane_size(const AVFrame *f, int32_t index) {
  int h;
  int ls;
  const AVPixFmtDescriptor *desc;
  if (f == NULL || index < 0 || index >= AV_NUM_DATA_POINTERS ||
      f->data[index] == NULL) {
    return 0;
  }
  ls = f->linesize[index];
  if (ls <= 0) {
    return 0;
  }
  if (f->nb_samples > 0) {
    return ls;
  }
  if (f->height <= 0) {
    return ls;
  }
  h = f->height;
  desc = av_pix_fmt_desc_get((enum AVPixelFormat)f->format);
  if (desc != NULL && index > 0) {
    h = AV_CEIL_RSHIFT(f->height, desc->log2_chroma_h);
  }
  if (h <= 0) {
    return 0;
  }
  return ls * h;
}

static int mbt_mem_read(void *opaque, uint8_t *buf, int buf_size) {
  mbt_mem_avio_t *m = (mbt_mem_avio_t *)opaque;
  int64_t rem;
  int n;
  if (m == NULL || buf == NULL || buf_size <= 0) {
    return AVERROR(EINVAL);
  }
  rem = m->size - m->pos;
  if (rem <= 0) {
    return AVERROR_EOF;
  }
  n = buf_size < rem ? buf_size : (int)rem;
  memcpy(buf, m->data + m->pos, (size_t)n);
  m->pos += n;
  return n;
}

static int64_t mbt_mem_seek(void *opaque, int64_t offset, int whence) {
  mbt_mem_avio_t *m = (mbt_mem_avio_t *)opaque;
  int64_t next;
  if (m == NULL) {
    return AVERROR(EINVAL);
  }
  if (whence == AVSEEK_SIZE) {
    return m->size;
  }
  next = m->pos;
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

/* ------------------------------------------------------------------ */
/* Allocator / error / last-result                                     */
/* ------------------------------------------------------------------ */

EMSCRIPTEN_KEEPALIVE
void *mbt_wasm_malloc(int32_t n) {
  return n > 0 ? malloc((size_t)n) : NULL;
}

EMSCRIPTEN_KEEPALIVE
void mbt_wasm_free(void *p) {
  if (p != NULL) {
    free(p);
  }
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_error_message(int32_t errnum, char *buf, int32_t cap) {
  if (buf == NULL || cap <= 0) {
    return AVERROR(EINVAL);
  }
  buf[0] = '\0';
  return av_strerror(errnum, buf, (size_t)cap);
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_strerror(int32_t errnum) {
  char tmp[MBT_STR_CAP];
  tmp[0] = '\0';
  av_strerror(errnum, tmp, sizeof(tmp));
  return mbt_store_str(tmp);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_last_handle(void) { return g_last_handle; }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_last_i64_lo(void) { return (int32_t)(uint32_t)g_last_i64; }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_last_i64_hi(void) {
  return (int32_t)(uint32_t)((uint64_t)g_last_i64 >> 32);
}

EMSCRIPTEN_KEEPALIVE
void *mbt_wasm_last_blob_ptr(void) { return g_blob; }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_last_blob_len(void) { return g_blob_len; }

EMSCRIPTEN_KEEPALIVE
void mbt_wasm_last_blob_free(void) { mbt_blob_clear(); }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_error_eof(void) { return AVERROR_EOF; }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_error_eagain(void) { return AVERROR(EAGAIN); }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_error_einval(void) { return AVERROR(EINVAL); }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_error_enomem(void) { return AVERROR(ENOMEM); }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_error_enoent(void) { return AVERROR(ENOENT); }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_error_enosys(void) { return AVERROR(ENOSYS); }

/* ------------------------------------------------------------------ */
/* AvUtil                                                              */
/* ------------------------------------------------------------------ */

EMSCRIPTEN_KEEPALIVE
uint32_t mbt_wasm_avutil_version(void) { return avutil_version(); }

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avutil_configuration(void) {
  return avutil_configuration();
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avutil_license(void) { return avutil_license(); }

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_pix_fmt_name(int32_t pix_fmt) {
  return mbt_store_str(av_get_pix_fmt_name((enum AVPixelFormat)pix_fmt));
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_pix_fmt_from_name(const char *name, int32_t len) {
  char tmp[128];
  if (mbt_copy_cstr(tmp, sizeof(tmp), name, len) < 0) {
    return (int32_t)AV_PIX_FMT_NONE;
  }
  return (int32_t)av_get_pix_fmt(tmp);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_pix_fmt_nb_planes(int32_t pix_fmt) {
  return av_pix_fmt_count_planes((enum AVPixelFormat)pix_fmt);
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_sample_fmt_name(int32_t sample_fmt) {
  return mbt_store_str(av_get_sample_fmt_name((enum AVSampleFormat)sample_fmt));
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_sample_fmt_from_name(const char *name, int32_t len) {
  char tmp[64];
  if (mbt_copy_cstr(tmp, sizeof(tmp), name, len) < 0) {
    return (int32_t)AV_SAMPLE_FMT_NONE;
  }
  return (int32_t)av_get_sample_fmt(tmp);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_bytes_per_sample(int32_t sample_fmt) {
  return av_get_bytes_per_sample((enum AVSampleFormat)sample_fmt);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_new(void) {
  int32_t id = mbt_ht_alloc(MBT_KIND_FRAME);
  AVFrame *f;
  if (id == 0) {
    return AVERROR(ENOMEM);
  }
  f = av_frame_alloc();
  if (f == NULL) {
    mbt_slot_close(&g_slots[id]);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.frame = f;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_close(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL) {
    return 0;
  }
  mbt_slot_close(s);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_unref(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  av_frame_unref(s->u.frame);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_get_buffer(int32_t handle, int32_t align) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  return av_frame_get_buffer(s->u.frame, align);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_make_writable(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  return av_frame_make_writable(s->u.frame);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_is_writable(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL) {
    return 0;
  }
  return av_frame_is_writable(s->u.frame);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_width(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  return (s == NULL || s->u.frame == NULL) ? 0 : s->u.frame->width;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_height(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  return (s == NULL || s->u.frame == NULL) ? 0 : s->u.frame->height;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_format(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  return (s == NULL || s->u.frame == NULL) ? (int32_t)AV_PIX_FMT_NONE
                                           : s->u.frame->format;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_nb_samples(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  return (s == NULL || s->u.frame == NULL) ? 0 : s->u.frame->nb_samples;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_sample_rate(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  return (s == NULL || s->u.frame == NULL) ? 0 : s->u.frame->sample_rate;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_channels(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  return (s == NULL || s->u.frame == NULL) ? 0 : s->u.frame->ch_layout.nb_channels;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_set_width(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  s->u.frame->width = v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_set_height(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  s->u.frame->height = v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_set_format(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  s->u.frame->format = v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_set_nb_samples(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  s->u.frame->nb_samples = v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_set_sample_rate(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  s->u.frame->sample_rate = v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_set_channels(int32_t handle, int32_t channels) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL || channels <= 0) {
    return AVERROR(EINVAL);
  }
  av_channel_layout_uninit(&s->u.frame->ch_layout);
  av_channel_layout_default(&s->u.frame->ch_layout, channels);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_has_plane(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL || index < 0 ||
      index >= AV_NUM_DATA_POINTERS) {
    return 0;
  }
  return s->u.frame->data[index] != NULL ? 1 : 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_plane_linesize(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL || index < 0 ||
      index >= AV_NUM_DATA_POINTERS) {
    return 0;
  }
  return s->u.frame->linesize[index];
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_plane_size(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL) {
    return 0;
  }
  return mbt_frame_plane_size(s->u.frame, index);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_copy_plane_from(int32_t handle, int32_t index,
                                       const uint8_t *src, int32_t len) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  int32_t cap;
  int rc;
  if (s == NULL || s->u.frame == NULL || src == NULL || len < 0) {
    return AVERROR(EINVAL);
  }
  if (!av_frame_is_writable(s->u.frame)) {
    rc = av_frame_make_writable(s->u.frame);
    if (rc < 0) {
      return rc;
    }
  }
  cap = mbt_frame_plane_size(s->u.frame, index);
  if (cap <= 0 || s->u.frame->data[index] == NULL || len > cap) {
    return AVERROR(EINVAL);
  }
  if (len > 0) {
    memcpy(s->u.frame->data[index], src, (size_t)len);
  }
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_copy_plane_to(int32_t handle, int32_t index, uint8_t *dst,
                                     int32_t len) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  int32_t cap;
  int32_t n;
  if (s == NULL || s->u.frame == NULL || dst == NULL || len < 0) {
    return AVERROR(EINVAL);
  }
  cap = mbt_frame_plane_size(s->u.frame, index);
  if (cap <= 0 || s->u.frame->data[index] == NULL) {
    return AVERROR(EINVAL);
  }
  n = len < cap ? len : cap;
  if (n > 0) {
    memcpy(dst, s->u.frame->data[index], (size_t)n);
  }
  return n;
}

/* ------------------------------------------------------------------ */
/* Packet                                                              */
/* ------------------------------------------------------------------ */

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_new(void) {
  int32_t id = mbt_ht_alloc(MBT_KIND_PACKET);
  AVPacket *pkt;
  if (id == 0) {
    return AVERROR(ENOMEM);
  }
  pkt = av_packet_alloc();
  if (pkt == NULL) {
    mbt_slot_close(&g_slots[id]);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.pkt = pkt;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_close(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  if (s == NULL) {
    return 0;
  }
  mbt_slot_close(s);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_unref(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  if (s == NULL || s->u.pkt == NULL) {
    return AVERROR(EINVAL);
  }
  av_packet_unref(s->u.pkt);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_size(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  return (s == NULL || s->u.pkt == NULL) ? 0 : s->u.pkt->size;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_stream_index(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  return (s == NULL || s->u.pkt == NULL) ? 0 : s->u.pkt->stream_index;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_flags(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  return (s == NULL || s->u.pkt == NULL) ? 0 : s->u.pkt->flags;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_pts(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  mbt_store_i64((s == NULL || s->u.pkt == NULL) ? AV_NOPTS_VALUE
                                                : s->u.pkt->pts);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_dts(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  mbt_store_i64((s == NULL || s->u.pkt == NULL) ? AV_NOPTS_VALUE
                                                : s->u.pkt->dts);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_set_stream_index(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  if (s == NULL || s->u.pkt == NULL) {
    return AVERROR(EINVAL);
  }
  s->u.pkt->stream_index = v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_set_flags(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  if (s == NULL || s->u.pkt == NULL) {
    return AVERROR(EINVAL);
  }
  s->u.pkt->flags = v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_set_pts(int32_t handle, int32_t lo, int32_t hi) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  if (s == NULL || s->u.pkt == NULL) {
    return AVERROR(EINVAL);
  }
  s->u.pkt->pts = mbt_join_i64(lo, hi);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_set_dts(int32_t handle, int32_t lo, int32_t hi) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  if (s == NULL || s->u.pkt == NULL) {
    return AVERROR(EINVAL);
  }
  s->u.pkt->dts = mbt_join_i64(lo, hi);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_set_data(int32_t handle, const uint8_t *data,
                                 int32_t len) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  int rc;
  if (s == NULL || s->u.pkt == NULL || len < 0) {
    return AVERROR(EINVAL);
  }
  av_packet_unref(s->u.pkt);
  rc = av_new_packet(s->u.pkt, len);
  if (rc < 0) {
    return rc;
  }
  if (len > 0 && data != NULL) {
    memcpy(s->u.pkt->data, data, (size_t)len);
  }
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_copy_data(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  uint8_t *buf;
  int32_t n;
  if (s == NULL || s->u.pkt == NULL) {
    return AVERROR(EINVAL);
  }
  n = s->u.pkt->size;
  if (n <= 0 || s->u.pkt->data == NULL) {
    mbt_blob_clear();
    return 0;
  }
  buf = (uint8_t *)av_malloc((size_t)n);
  if (buf == NULL) {
    return AVERROR(ENOMEM);
  }
  memcpy(buf, s->u.pkt->data, (size_t)n);
  mbt_blob_take(buf, n);
  return n;
}

/* ------------------------------------------------------------------ */
/* AvCodec                                                             */
/* ------------------------------------------------------------------ */

EMSCRIPTEN_KEEPALIVE
uint32_t mbt_wasm_avcodec_version(void) { return avcodec_version(); }

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avcodec_license(void) { return avcodec_license(); }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_find_decoder(int32_t codec_id) {
  return avcodec_find_decoder((enum AVCodecID)codec_id) != NULL ? 1 : 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_find_decoder_by_name(const char *name, int32_t len) {
  char tmp[128];
  const AVCodec *c;
  if (name == NULL || len <= 0 || len >= 128) {
    return 0;
  }
  memcpy(tmp, name, (size_t)len);
  tmp[len] = '\0';
  c = avcodec_find_decoder_by_name(tmp);
  return c != NULL ? (int32_t)c->id : 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_find_encoder(int32_t codec_id) {
  return avcodec_find_encoder((enum AVCodecID)codec_id) != NULL ? 1 : 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_find_encoder_by_name(const char *name, int32_t len) {
  char tmp[128];
  const AVCodec *c;
  if (name == NULL || len <= 0 || len >= 128) {
    return 0;
  }
  memcpy(tmp, name, (size_t)len);
  tmp[len] = '\0';
  c = avcodec_find_encoder_by_name(tmp);
  return c != NULL ? (int32_t)c->id : 0;
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avcodec_name(int32_t codec_id) {
  return mbt_store_str(avcodec_get_name((enum AVCodecID)codec_id));
}

static int32_t mbt_codec_alloc(int32_t codec_id, int encoder) {
  const AVCodec *codec =
      encoder ? avcodec_find_encoder((enum AVCodecID)codec_id)
              : avcodec_find_decoder((enum AVCodecID)codec_id);
  AVCodecContext *ctx;
  int32_t id;
  if (codec == NULL) {
    return AVERROR_DECODER_NOT_FOUND;
  }
  id = mbt_ht_alloc(MBT_KIND_CODEC);
  if (id == 0) {
    return AVERROR(ENOMEM);
  }
  ctx = avcodec_alloc_context3(codec);
  if (ctx == NULL) {
    mbt_slot_close(&g_slots[id]);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.codec.ctx = ctx;
  g_slots[id].u.codec.codec = codec;
  g_slots[id].u.codec.opened = 0;
  g_slots[id].u.codec.encoder = encoder;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_alloc_context(int32_t codec_id, int32_t encoder) {
  return mbt_codec_alloc(codec_id, encoder != 0);
}

static void mbt_ensure_subtitle_header(AVCodecContext *ctx, const AVCodec *codec) {
  static const char kDefaultAssHeader[] =
      "[Script Info]\r\n"
      "ScriptType: v4.00+\r\n\r\n"
      "[V4+ Styles]\r\n"
      "Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, "
      "OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, "
      "ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, "
      "Alignment, MarginL, MarginR, MarginV, Encoding\r\n"
      "Style: Default,Arial,16,&Hffffff,&Hffffff,&H0,&H0,0,0,0,0,"
      "100,100,0,0,1,1,0,2,10,10,10,1\r\n\r\n"
      "[Events]\r\n"
      "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\r\n";
  if (ctx != NULL && codec != NULL && codec->type == AVMEDIA_TYPE_SUBTITLE &&
      av_codec_is_encoder(codec) && ctx->subtitle_header == NULL) {
    size_t n = sizeof(kDefaultAssHeader) - 1;
    uint8_t *hdr = (uint8_t *)av_malloc(n + 1);
    if (hdr != NULL) {
      memcpy(hdr, kDefaultAssHeader, n + 1);
      ctx->subtitle_header = hdr;
      ctx->subtitle_header_size = (int)n;
    }
  }
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_open(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  int ret;
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.codec == NULL) {
    return AVERROR(EINVAL);
  }
  if (s->u.codec.opened) {
    return AVERROR(EINVAL);
  }
  mbt_ensure_subtitle_header(s->u.codec.ctx, s->u.codec.codec);
  ret = avcodec_open2(s->u.codec.ctx, s->u.codec.codec, NULL);
  if (ret >= 0) {
    s->u.codec.opened = 1;
  }
  return ret;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_close(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL) {
    return 0;
  }
  mbt_slot_close(s);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_is_open(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  return (s != NULL && s->u.codec.opened && s->u.codec.ctx != NULL) ? 1 : 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_flush_buffers(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || !s->u.codec.opened) {
    return AVERROR(EINVAL);
  }
  avcodec_flush_buffers(s->u.codec.ctx);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_width(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened || v <= 0) {
    return AVERROR(EINVAL);
  }
  s->u.codec.ctx->width = v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_height(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened || v <= 0) {
    return AVERROR(EINVAL);
  }
  s->u.codec.ctx->height = v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_pix_fmt(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened) {
    return AVERROR(EINVAL);
  }
  s->u.codec.ctx->pix_fmt = (enum AVPixelFormat)v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_sample_fmt(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened) {
    return AVERROR(EINVAL);
  }
  s->u.codec.ctx->sample_fmt = (enum AVSampleFormat)v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_sample_rate(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened || v <= 0) {
    return AVERROR(EINVAL);
  }
  s->u.codec.ctx->sample_rate = v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_channels(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened || v <= 0) {
    return AVERROR(EINVAL);
  }
  av_channel_layout_default(&s->u.codec.ctx->ch_layout, v);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_channel_layout(int32_t handle, int32_t lo,
                                            int32_t hi) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  uint64_t mask;
  int rc;
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened) {
    return AVERROR(EINVAL);
  }
  mask = (uint64_t)mbt_join_i64(lo, hi);
  av_channel_layout_uninit(&s->u.codec.ctx->ch_layout);
  rc = av_channel_layout_from_mask(&s->u.codec.ctx->ch_layout, mask);
  return rc;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_bit_rate(int32_t handle, int32_t lo, int32_t hi) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened) {
    return AVERROR(EINVAL);
  }
  s->u.codec.ctx->bit_rate = mbt_join_i64(lo, hi);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_gop_size(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened) {
    return AVERROR(EINVAL);
  }
  s->u.codec.ctx->gop_size = v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_max_b_frames(int32_t handle, int32_t v) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened) {
    return AVERROR(EINVAL);
  }
  s->u.codec.ctx->max_b_frames = v;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_time_base(int32_t handle, int32_t num,
                                       int32_t den) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened || den == 0) {
    return AVERROR(EINVAL);
  }
  s->u.codec.ctx->time_base.num = num;
  s->u.codec.ctx->time_base.den = den;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_send_packet(int32_t ctx_h, int32_t pkt_h) {
  mbt_slot *cs = mbt_ht_get(ctx_h, MBT_KIND_CODEC);
  mbt_slot *ps;
  if (cs == NULL || cs->u.codec.ctx == NULL || !cs->u.codec.opened) {
    return AVERROR(EINVAL);
  }
  if (pkt_h == 0) {
    return avcodec_send_packet(cs->u.codec.ctx, NULL);
  }
  ps = mbt_ht_get(pkt_h, MBT_KIND_PACKET);
  if (ps == NULL || ps->u.pkt == NULL) {
    return AVERROR(EINVAL);
  }
  return avcodec_send_packet(cs->u.codec.ctx, ps->u.pkt);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_receive_frame(int32_t ctx_h) {
  mbt_slot *cs = mbt_ht_get(ctx_h, MBT_KIND_CODEC);
  int32_t id;
  int rc;
  g_last_handle = 0;
  if (cs == NULL || cs->u.codec.ctx == NULL || !cs->u.codec.opened) {
    return AVERROR(EINVAL);
  }
  id = mbt_wasm_frame_new();
  if (id < 0) {
    return id;
  }
  rc = avcodec_receive_frame(cs->u.codec.ctx, g_slots[id].u.frame);
  if (rc < 0) {
    mbt_slot_close(&g_slots[id]);
    return rc;
  }
  g_last_handle = id;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_send_frame(int32_t ctx_h, int32_t frame_h) {
  mbt_slot *cs = mbt_ht_get(ctx_h, MBT_KIND_CODEC);
  mbt_slot *fs;
  if (cs == NULL || cs->u.codec.ctx == NULL || !cs->u.codec.opened) {
    return AVERROR(EINVAL);
  }
  if (frame_h == 0) {
    return avcodec_send_frame(cs->u.codec.ctx, NULL);
  }
  fs = mbt_ht_get(frame_h, MBT_KIND_FRAME);
  if (fs == NULL || fs->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  if (cs->u.codec.ctx->codec_type == AVMEDIA_TYPE_AUDIO &&
      fs->u.frame->ch_layout.nb_channels == 0 &&
      cs->u.codec.ctx->ch_layout.nb_channels > 0) {
    int ret =
        av_channel_layout_copy(&fs->u.frame->ch_layout, &cs->u.codec.ctx->ch_layout);
    if (ret < 0) {
      return ret;
    }
  }
  return avcodec_send_frame(cs->u.codec.ctx, fs->u.frame);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_receive_packet(int32_t ctx_h) {
  mbt_slot *cs = mbt_ht_get(ctx_h, MBT_KIND_CODEC);
  int32_t id;
  int rc;
  g_last_handle = 0;
  if (cs == NULL || cs->u.codec.ctx == NULL || !cs->u.codec.opened) {
    return AVERROR(EINVAL);
  }
  id = mbt_wasm_packet_new();
  if (id < 0) {
    return id;
  }
  rc = avcodec_receive_packet(cs->u.codec.ctx, g_slots[id].u.pkt);
  if (rc < 0) {
    mbt_slot_close(&g_slots[id]);
    return rc;
  }
  g_last_handle = id;
  return 0;
}

/* ------------------------------------------------------------------ */
/* AvFormat                                                            */
/* ------------------------------------------------------------------ */

EMSCRIPTEN_KEEPALIVE
uint32_t mbt_wasm_avformat_version(void) { return avformat_version(); }

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avformat_license(void) { return avformat_license(); }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_probe_buffer(const uint8_t *data, int32_t len) {
  mbt_mem_avio_t mem;
  unsigned char *avio_buf;
  AVIOContext *avio;
  AVFormatContext *fmt;
  int rc;
  int32_t streams;
  if (data == NULL || len <= 0) {
    return AVERROR(EINVAL);
  }
  mem.data = (uint8_t *)(uintptr_t)data;
  mem.size = (int64_t)len;
  mem.pos = 0;
  avio_buf = (unsigned char *)av_malloc(4096);
  if (avio_buf == NULL) {
    return AVERROR(ENOMEM);
  }
  avio = avio_alloc_context(avio_buf, 4096, 0, &mem, mbt_mem_read, NULL,
                            mbt_mem_seek);
  if (avio == NULL) {
    av_free(avio_buf);
    return AVERROR(ENOMEM);
  }
  fmt = avformat_alloc_context();
  if (fmt == NULL) {
    avio_context_free(&avio);
    return AVERROR(ENOMEM);
  }
  fmt->pb = avio;
  fmt->flags |= AVFMT_FLAG_CUSTOM_IO;
  rc = avformat_open_input(&fmt, NULL, NULL, NULL);
  if (rc < 0) {
    avformat_free_context(fmt);
    avio_context_free(&avio);
    return rc;
  }
  rc = avformat_find_stream_info(fmt, NULL);
  streams = rc < 0 ? rc : (int32_t)fmt->nb_streams;
  if (fmt->pb == avio) {
    fmt->pb = NULL;
  }
  avformat_close_input(&fmt);
  avio_context_free(&avio);
  return streams;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_open_input_bytes(const uint8_t *data, int32_t len,
                                  const char *hint, int32_t hint_len) {
  mbt_mem_avio_t *mem;
  unsigned char *avio_buf;
  AVIOContext *avio;
  AVFormatContext *ctx;
  const AVInputFormat *iformat = NULL;
  int32_t id;
  int rc;
  if (data == NULL || len <= 0) {
    return AVERROR(EINVAL);
  }
  mem = (mbt_mem_avio_t *)av_mallocz(sizeof(*mem));
  if (mem == NULL) {
    return AVERROR(ENOMEM);
  }
  mem->data = (uint8_t *)av_malloc((size_t)len);
  if (mem->data == NULL) {
    av_free(mem);
    return AVERROR(ENOMEM);
  }
  memcpy(mem->data, data, (size_t)len);
  mem->size = (int64_t)len;
  mem->pos = 0;
  avio_buf = (unsigned char *)av_malloc(4096);
  if (avio_buf == NULL) {
    av_free(mem->data);
    av_free(mem);
    return AVERROR(ENOMEM);
  }
  avio = avio_alloc_context(avio_buf, 4096, 0, mem, mbt_mem_read, NULL,
                            mbt_mem_seek);
  if (avio == NULL) {
    av_free(avio_buf);
    av_free(mem->data);
    av_free(mem);
    return AVERROR(ENOMEM);
  }
  if (hint != NULL && hint_len > 0) {
    char hbuf[128];
    if (mbt_copy_cstr(hbuf, sizeof(hbuf), hint, hint_len) >= 0) {
      iformat = av_find_input_format(hbuf);
      if (iformat == NULL) {
        mbt_free_mem_avio(avio, mem);
        return AVERROR_DEMUXER_NOT_FOUND;
      }
    }
  }
  ctx = avformat_alloc_context();
  if (ctx == NULL) {
    mbt_free_mem_avio(avio, mem);
    return AVERROR(ENOMEM);
  }
  ctx->pb = avio;
  ctx->flags |= AVFMT_FLAG_CUSTOM_IO;
  rc = avformat_open_input(&ctx, NULL, iformat, NULL);
  if (rc < 0) {
    mbt_free_mem_avio(avio, mem);
    return rc;
  }
  rc = avformat_find_stream_info(ctx, NULL);
  if (rc < 0) {
    if (ctx->pb == avio) {
      ctx->pb = NULL;
    }
    avformat_close_input(&ctx);
    mbt_free_mem_avio(avio, mem);
    return rc;
  }
  id = mbt_ht_alloc(MBT_KIND_FMT_IN);
  if (id == 0) {
    if (ctx->pb == avio) {
      ctx->pb = NULL;
    }
    avformat_close_input(&ctx);
    mbt_free_mem_avio(avio, mem);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.fmt_in.ctx = ctx;
  g_slots[id].u.fmt_in.avio = avio;
  g_slots[id].u.fmt_in.mem = mem;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_close_input(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  if (s == NULL) {
    return 0;
  }
  mbt_slot_close(s);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_stream_count(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  if (s == NULL || s->u.fmt_in.ctx == NULL) {
    return 0;
  }
  return (int32_t)s->u.fmt_in.ctx->nb_streams;
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_fmt_format_name(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  if (s == NULL || s->u.fmt_in.ctx == NULL || s->u.fmt_in.ctx->iformat == NULL) {
    return mbt_store_str("");
  }
  return mbt_store_str(s->u.fmt_in.ctx->iformat->name);
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_fmt_stream_codec_name(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  if (st == NULL || st->codecpar == NULL) {
    return mbt_store_str("");
  }
  return mbt_store_str(avcodec_get_name(st->codecpar->codec_id));
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_stream_codec_id(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  if (st == NULL || st->codecpar == NULL) {
    return -1;
  }
  return (int32_t)st->codecpar->codec_id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_stream_width(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  if (st == NULL || st->codecpar == NULL) {
    return 0;
  }
  return st->codecpar->width;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_stream_height(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  if (st == NULL || st->codecpar == NULL) {
    return 0;
  }
  return st->codecpar->height;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_stream_media_type(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  if (st == NULL || st->codecpar == NULL) {
    return -1000;
  }
  return (int32_t)st->codecpar->codec_type;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_stream_duration(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  if (st == NULL) {
    mbt_store_i64(AV_NOPTS_VALUE);
    return AVERROR(EINVAL);
  }
  mbt_store_i64(st->duration);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_duration(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  if (s == NULL || s->u.fmt_in.ctx == NULL) {
    mbt_store_i64(-1);
    return AVERROR(EINVAL);
  }
  mbt_store_i64(s->u.fmt_in.ctx->duration);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_stream_time_base_num(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  return st == NULL ? 0 : st->time_base.num;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_stream_time_base_den(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  return st == NULL ? 0 : st->time_base.den;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_stream_nb_frames(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  if (st == NULL) {
    mbt_store_i64(0);
    return AVERROR(EINVAL);
  }
  mbt_store_i64(st->nb_frames);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_stream_avg_frame_rate_num(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  return st == NULL ? 0 : st->avg_frame_rate.num;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_stream_avg_frame_rate_den(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  return st == NULL ? 0 : st->avg_frame_rate.den;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_stream_metadata_count(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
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

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_fmt_stream_metadata_key(int32_t handle, int32_t index,
                                             int32_t n) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  const AVDictionaryEntry *e =
      st == NULL ? NULL : mbt_dict_nth(st->metadata, n);
  return mbt_store_str(e == NULL ? "" : e->key);
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_fmt_stream_metadata_value(int32_t handle, int32_t index,
                                               int32_t n) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  const AVDictionaryEntry *e =
      st == NULL ? NULL : mbt_dict_nth(st->metadata, n);
  return mbt_store_str(e == NULL || e->value == NULL ? "" : e->value);
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_fmt_stream_metadata_get(int32_t handle, int32_t index,
                                             const char *key, int32_t key_len) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVStream *st =
      s == NULL ? NULL : mbt_stream(s->u.fmt_in.ctx, index);
  char kbuf[256];
  const AVDictionaryEntry *e;
  if (st == NULL || st->metadata == NULL ||
      mbt_copy_cstr(kbuf, sizeof(kbuf), key, key_len) < 0) {
    return mbt_store_str("");
  }
  e = av_dict_get(st->metadata, kbuf, NULL, 0);
  return mbt_store_str(e == NULL || e->value == NULL ? "" : e->value);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_find_best_stream(int32_t handle, int32_t media_type) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  const AVCodec *decoder = NULL;
  if (s == NULL || s->u.fmt_in.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  return av_find_best_stream(s->u.fmt_in.ctx, (enum AVMediaType)media_type, -1,
                             -1, &decoder, 0);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_seek_frame(int32_t handle, int32_t stream_index, int32_t ts_lo,
                            int32_t ts_hi, int32_t flags) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  if (s == NULL || s->u.fmt_in.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  mbt_wasm_arm_interrupt(s);
  return av_seek_frame(s->u.fmt_in.ctx, stream_index, mbt_join_i64(ts_lo, ts_hi),
                       flags);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_read_packet(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  int32_t id;
  int rc;
  g_last_handle = 0;
  if (s == NULL || s->u.fmt_in.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  mbt_wasm_arm_interrupt(s);
  id = mbt_wasm_packet_new();
  if (id < 0) {
    return id;
  }
  rc = av_read_frame(s->u.fmt_in.ctx, g_slots[id].u.pkt);
  if (rc < 0) {
    mbt_slot_close(&g_slots[id]);
    return rc;
  }
  g_last_handle = id;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_open_output_bytes(const char *format_name, int32_t len) {
  char fname[128];
  AVFormatContext *ctx = NULL;
  int rc;
  int32_t id;
  if (mbt_copy_cstr(fname, sizeof(fname), format_name, len) < 0) {
    return AVERROR(EINVAL);
  }
  rc = avformat_alloc_output_context2(&ctx, NULL, fname, NULL);
  if (rc < 0 || ctx == NULL) {
    return rc < 0 ? rc : AVERROR(ENOMEM);
  }
  rc = avio_open_dyn_buf(&ctx->pb);
  if (rc < 0) {
    avformat_free_context(ctx);
    return rc;
  }
  id = mbt_ht_alloc(MBT_KIND_FMT_OUT);
  if (id == 0) {
    uint8_t *buf = NULL;
    avio_close_dyn_buf(ctx->pb, &buf);
    ctx->pb = NULL;
    av_free(buf);
    avformat_free_context(ctx);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.fmt_out.ctx = ctx;
  g_slots[id].u.fmt_out.is_memory = 1;
  g_slots[id].u.fmt_out.header_written = 0;
  g_slots[id].u.fmt_out.trailer_written = 0;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_close_output(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  if (s == NULL) {
    return 0;
  }
  mbt_slot_close(s);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_output_stream_count(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  if (s == NULL || s->u.fmt_out.ctx == NULL) {
    return 0;
  }
  return (int32_t)s->u.fmt_out.ctx->nb_streams;
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_fmt_output_format_name(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  if (s == NULL || s->u.fmt_out.ctx == NULL ||
      s->u.fmt_out.ctx->oformat == NULL) {
    return mbt_store_str("");
  }
  return mbt_store_str(s->u.fmt_out.ctx->oformat->name);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_add_stream(int32_t handle, int32_t codec_id) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVStream *st;
  if (s == NULL || s->u.fmt_out.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  st = avformat_new_stream(s->u.fmt_out.ctx, NULL);
  if (st == NULL || st->codecpar == NULL) {
    return AVERROR(ENOMEM);
  }
  st->id = (int)(s->u.fmt_out.ctx->nb_streams - 1);
  st->codecpar->codec_id = (enum AVCodecID)codec_id;
  st->codecpar->codec_type = avcodec_get_type((enum AVCodecID)codec_id);
  return st->index;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_copy_parameters(int32_t dst_h, int32_t dst_index, int32_t src_h,
                                 int32_t src_index) {
  mbt_slot *ds = mbt_ht_get(dst_h, MBT_KIND_FMT_OUT);
  mbt_slot *ss = mbt_ht_get(src_h, MBT_KIND_FMT_IN);
  AVStream *dst_st;
  AVStream *src_st;
  int ret;
  if (ds == NULL || ss == NULL) {
    return AVERROR(EINVAL);
  }
  dst_st = mbt_stream(ds->u.fmt_out.ctx, dst_index);
  src_st = mbt_stream(ss->u.fmt_in.ctx, src_index);
  if (dst_st == NULL || src_st == NULL || dst_st->codecpar == NULL ||
      src_st->codecpar == NULL) {
    return AVERROR(EINVAL);
  }
  ret = avcodec_parameters_copy(dst_st->codecpar, src_st->codecpar);
  if (ret < 0) {
    return ret;
  }
  dst_st->time_base = src_st->time_base;
  dst_st->avg_frame_rate = src_st->avg_frame_rate;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_set_stream_time_base(int32_t handle, int32_t index, int32_t num,
                                      int32_t den) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVStream *st = s == NULL ? NULL : mbt_stream(s->u.fmt_out.ctx, index);
  if (st == NULL || den == 0) {
    return AVERROR(EINVAL);
  }
  st->time_base.num = num;
  st->time_base.den = den;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_set_stream_audio(int32_t handle, int32_t index,
                                  int32_t sample_rate, int32_t channels) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVStream *st = s == NULL ? NULL : mbt_stream(s->u.fmt_out.ctx, index);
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

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_set_stream_video(int32_t handle, int32_t index,
                                  int32_t codec_id, int32_t width,
                                  int32_t height, int32_t pix_fmt,
                                  int32_t time_base_num, int32_t time_base_den,
                                  int32_t bit_rate_lo, int32_t bit_rate_hi) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVStream *st = s == NULL ? NULL : mbt_stream(s->u.fmt_out.ctx, index);
  int64_t bit_rate = mbt_join_i64(bit_rate_lo, bit_rate_hi);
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
  mbt_assign_codec_tag(s->u.fmt_out.ctx, st);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_set_stream_extradata(int32_t handle, int32_t index,
                                      const uint8_t *data, int32_t len) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVStream *st = s == NULL ? NULL : mbt_stream(s->u.fmt_out.ctx, index);
  uint8_t *buf;
  if (st == NULL || st->codecpar == NULL || len < 0) {
    return AVERROR(EINVAL);
  }
  av_freep(&st->codecpar->extradata);
  st->codecpar->extradata_size = 0;
  if (len == 0) {
    return 0;
  }
  if (data == NULL) {
    return AVERROR(EINVAL);
  }
  buf = (uint8_t *)av_mallocz((size_t)len + AV_INPUT_BUFFER_PADDING_SIZE);
  if (buf == NULL) {
    return AVERROR(ENOMEM);
  }
  memcpy(buf, data, (size_t)len);
  st->codecpar->extradata = buf;
  st->codecpar->extradata_size = len;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_copy_codec_parameters(int32_t handle, int32_t index,
                                       int32_t codec_id, int32_t width,
                                       int32_t height, int32_t format,
                                       const uint8_t *extra, int32_t extra_len,
                                       int32_t bit_rate_lo,
                                       int32_t bit_rate_hi) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVStream *st = s == NULL ? NULL : mbt_stream(s->u.fmt_out.ctx, index);
  int64_t bit_rate = mbt_join_i64(bit_rate_lo, bit_rate_hi);
  if (st == NULL || st->codecpar == NULL || extra_len < 0) {
    return AVERROR(EINVAL);
  }
  if (codec_id > 0) {
    st->codecpar->codec_id = (enum AVCodecID)codec_id;
    st->codecpar->codec_type = avcodec_get_type((enum AVCodecID)codec_id);
  }
  if (width > 0) {
    st->codecpar->width = width;
  }
  if (height > 0) {
    st->codecpar->height = height;
  }
  st->codecpar->format = format;
  if (bit_rate > 0) {
    st->codecpar->bit_rate = bit_rate;
  }
  if (extra_len > 0 && extra != NULL) {
    uint8_t *buf =
        (uint8_t *)av_mallocz((size_t)extra_len + AV_INPUT_BUFFER_PADDING_SIZE);
    if (buf == NULL) {
      return AVERROR(ENOMEM);
    }
    memcpy(buf, extra, (size_t)extra_len);
    av_freep(&st->codecpar->extradata);
    st->codecpar->extradata = buf;
    st->codecpar->extradata_size = extra_len;
  }
  mbt_assign_codec_tag(s->u.fmt_out.ctx, st);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_output_stream_width(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVStream *st = s == NULL ? NULL : mbt_stream(s->u.fmt_out.ctx, index);
  if (st == NULL || st->codecpar == NULL) {
    return 0;
  }
  return st->codecpar->width;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_output_stream_height(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVStream *st = s == NULL ? NULL : mbt_stream(s->u.fmt_out.ctx, index);
  if (st == NULL || st->codecpar == NULL) {
    return 0;
  }
  return st->codecpar->height;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_output_stream_time_base_num(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVStream *st = s == NULL ? NULL : mbt_stream(s->u.fmt_out.ctx, index);
  return st == NULL ? 0 : st->time_base.num;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_output_stream_time_base_den(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVStream *st = s == NULL ? NULL : mbt_stream(s->u.fmt_out.ctx, index);
  return st == NULL ? 0 : st->time_base.den;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_write_header(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  int ret;
  if (s == NULL || s->u.fmt_out.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  if (s->u.fmt_out.header_written) {
    return 0;
  }
  ret = avformat_write_header(s->u.fmt_out.ctx, NULL);
  if (ret >= 0) {
    s->u.fmt_out.header_written = 1;
  }
  return ret;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_write_packet(int32_t handle, int32_t pkt_h) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  mbt_slot *ps = mbt_ht_get(pkt_h, MBT_KIND_PACKET);
  if (s == NULL || s->u.fmt_out.ctx == NULL || ps == NULL || ps->u.pkt == NULL ||
      !s->u.fmt_out.header_written || s->u.fmt_out.trailer_written) {
    return AVERROR(EINVAL);
  }
  return av_write_frame(s->u.fmt_out.ctx, ps->u.pkt);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_interleaved_write_frame(int32_t handle, int32_t pkt_h) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  mbt_slot *ps = mbt_ht_get(pkt_h, MBT_KIND_PACKET);
  AVPacket *dup;
  int ret;
  if (s == NULL || s->u.fmt_out.ctx == NULL || ps == NULL || ps->u.pkt == NULL ||
      !s->u.fmt_out.header_written || s->u.fmt_out.trailer_written) {
    return AVERROR(EINVAL);
  }
  dup = av_packet_clone(ps->u.pkt);
  if (dup == NULL) {
    return AVERROR(ENOMEM);
  }
  ret = av_interleaved_write_frame(s->u.fmt_out.ctx, dup);
  av_packet_free(&dup);
  return ret;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_write_trailer(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  int ret;
  if (s == NULL || s->u.fmt_out.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  if (!s->u.fmt_out.header_written) {
    return AVERROR(EINVAL);
  }
  if (s->u.fmt_out.trailer_written) {
    return 0;
  }
  ret = av_write_trailer(s->u.fmt_out.ctx);
  if (ret >= 0) {
    s->u.fmt_out.trailer_written = 1;
  }
  return ret;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_finalize_output(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVFormatContext *ctx;
  int ret;
  if (s == NULL || s->u.fmt_out.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  ctx = s->u.fmt_out.ctx;
  if (s->u.fmt_out.header_written && !s->u.fmt_out.trailer_written) {
    ret = av_write_trailer(ctx);
    if (ret < 0) {
      mbt_fmt_out_close(s, 0);
      mbt_slot_close(s);
      return ret;
    }
    s->u.fmt_out.trailer_written = 1;
  }
  if (s->u.fmt_out.is_memory && ctx->pb != NULL) {
    uint8_t *buf = NULL;
    int size = avio_close_dyn_buf(ctx->pb, &buf);
    ctx->pb = NULL;
    if (size < 0) {
      av_free(buf);
      avformat_free_context(ctx);
      s->u.fmt_out.ctx = NULL;
      mbt_slot_close(s);
      return size;
    }
    mbt_blob_take(buf, size);
    avformat_free_context(ctx);
    s->u.fmt_out.ctx = NULL;
    mbt_slot_close(s);
    return size;
  }
  mbt_blob_clear();
  mbt_fmt_out_close(s, 0);
  mbt_slot_close(s);
  return 0;
}

/* ------------------------------------------------------------------ */
/* SwScale                                                             */
/* ------------------------------------------------------------------ */

EMSCRIPTEN_KEEPALIVE
uint32_t mbt_wasm_swscale_version(void) { return swscale_version(); }

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_swscale_license(void) { return swscale_license(); }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_sws_is_supported_input(int32_t pix_fmt) {
  return sws_isSupportedInput((enum AVPixelFormat)pix_fmt);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_sws_is_supported_output(int32_t pix_fmt) {
  return sws_isSupportedOutput((enum AVPixelFormat)pix_fmt);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_sws_is_supported_endianness_conversion(int32_t pix_fmt) {
  return sws_isSupportedEndiannessConversion((enum AVPixelFormat)pix_fmt);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_sws_get_context(int32_t src_w, int32_t src_h, int32_t src_fmt,
                                 int32_t dst_w, int32_t dst_h, int32_t dst_fmt,
                                 int32_t flags) {
  struct SwsContext *ctx;
  int32_t id;
  if (src_w <= 0 || src_h <= 0 || dst_w <= 0 || dst_h <= 0 ||
      src_fmt == (int32_t)AV_PIX_FMT_NONE ||
      dst_fmt == (int32_t)AV_PIX_FMT_NONE) {
    return AVERROR(EINVAL);
  }
  ctx = sws_getContext(src_w, src_h, (enum AVPixelFormat)src_fmt, dst_w, dst_h,
                       (enum AVPixelFormat)dst_fmt, flags, NULL, NULL, NULL);
  if (ctx == NULL) {
    return AVERROR(EINVAL);
  }
  id = mbt_ht_alloc(MBT_KIND_SWS);
  if (id == 0) {
    sws_freeContext(ctx);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.sws.ctx = ctx;
  g_slots[id].u.sws.src_w = src_w;
  g_slots[id].u.sws.src_h = src_h;
  g_slots[id].u.sws.src_fmt = src_fmt;
  g_slots[id].u.sws.dst_w = dst_w;
  g_slots[id].u.sws.dst_h = dst_h;
  g_slots[id].u.sws.dst_fmt = dst_fmt;
  g_slots[id].u.sws.flags = flags;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_sws_scale_slice(int32_t ctx_h, int32_t src_h,
                                 int32_t src_slice_y, int32_t src_slice_h,
                                 int32_t dst_h) {
  mbt_slot *cs = mbt_ht_get(ctx_h, MBT_KIND_SWS);
  mbt_slot *ss = mbt_ht_get(src_h, MBT_KIND_FRAME);
  mbt_slot *ds = mbt_ht_get(dst_h, MBT_KIND_FRAME);
  AVFrame *src;
  AVFrame *dst;
  const uint8_t *src_slice[4];
  uint8_t *dst_plane[4];
  int src_stride[4];
  int dst_stride[4];
  int i;
  if (cs == NULL || cs->u.sws.ctx == NULL || ss == NULL || ds == NULL ||
      ss->u.frame == NULL || ds->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  src = ss->u.frame;
  dst = ds->u.frame;
  if (src->height <= 0 || src_slice_y < 0 || src_slice_h <= 0 ||
      src_slice_y > src->height - src_slice_h ||
      src->width != cs->u.sws.src_w ||
      src->height != cs->u.sws.src_h || src->format != cs->u.sws.src_fmt ||
      dst->width != cs->u.sws.dst_w || dst->height != cs->u.sws.dst_h ||
      dst->format != cs->u.sws.dst_fmt) {
    return AVERROR(EINVAL);
  }
  for (i = 0; i < 4; i++) {
    src_slice[i] = src->data[i];
    src_stride[i] = src->linesize[i];
    dst_plane[i] = dst->data[i];
    dst_stride[i] = dst->linesize[i];
  }
  if (src_slice[0] == NULL || dst_plane[0] == NULL) {
    return AVERROR(EINVAL);
  }
  return sws_scale(cs->u.sws.ctx, src_slice, src_stride, (int)src_slice_y,
                   (int)src_slice_h, dst_plane, dst_stride);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_sws_scale(int32_t ctx_h, int32_t src_h, int32_t dst_h) {
  mbt_slot *ss = mbt_ht_get(src_h, MBT_KIND_FRAME);
  if (ss == NULL || ss->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  return mbt_wasm_sws_scale_slice(ctx_h, src_h, 0, ss->u.frame->height, dst_h);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_sws_free(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_SWS);
  if (s == NULL) {
    return 0;
  }
  mbt_slot_close(s);
  return 0;
}

/* ------------------------------------------------------------------ */
/* SwResample                                                          */
/* ------------------------------------------------------------------ */

EMSCRIPTEN_KEEPALIVE
uint32_t mbt_wasm_swresample_version(void) { return swresample_version(); }

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_swresample_configuration(void) {
  return swresample_configuration();
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_swresample_license(void) { return swresample_license(); }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_swresample_open(int32_t in_layout_lo, int32_t in_layout_hi,
                                 int32_t in_fmt, int32_t in_rate,
                                 int32_t out_layout_lo, int32_t out_layout_hi,
                                 int32_t out_fmt, int32_t out_rate) {
  uint64_t in_layout = (uint64_t)mbt_join_i64(in_layout_lo, in_layout_hi);
  uint64_t out_layout = (uint64_t)mbt_join_i64(out_layout_lo, out_layout_hi);
  AVChannelLayout in_ch;
  AVChannelLayout out_ch;
  SwrContext *swr = NULL;
  int ret;
  int32_t id;
  if (in_layout == 0 || out_layout == 0 || in_fmt < 0 || out_fmt < 0 ||
      in_rate <= 0 || out_rate <= 0) {
    return AVERROR(EINVAL);
  }
  ret = av_channel_layout_from_mask(&in_ch, in_layout);
  if (ret < 0) {
    return ret;
  }
  ret = av_channel_layout_from_mask(&out_ch, out_layout);
  if (ret < 0) {
    av_channel_layout_uninit(&in_ch);
    return ret;
  }
  ret = swr_alloc_set_opts2(&swr, &out_ch, (enum AVSampleFormat)out_fmt,
                            out_rate, &in_ch, (enum AVSampleFormat)in_fmt,
                            in_rate, 0, NULL);
  av_channel_layout_uninit(&in_ch);
  av_channel_layout_uninit(&out_ch);
  if (ret < 0) {
    return ret;
  }
  ret = swr_init(swr);
  if (ret < 0) {
    swr_free(&swr);
    return ret;
  }
  id = mbt_ht_alloc(MBT_KIND_SWR);
  if (id == 0) {
    swr_free(&swr);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.swr.ctx = swr;
  g_slots[id].u.swr.in_layout = in_layout;
  g_slots[id].u.swr.out_layout = out_layout;
  g_slots[id].u.swr.in_fmt = in_fmt;
  g_slots[id].u.swr.out_fmt = out_fmt;
  g_slots[id].u.swr.in_rate = in_rate;
  g_slots[id].u.swr.out_rate = out_rate;
  return id;
}

static int32_t mbt_swr_convert_impl(mbt_slot *hs, AVFrame *in) {
  int32_t in_samples = in != NULL ? in->nb_samples : 0;
  int est;
  int32_t id;
  AVFrame *out;
  int ret;
  g_last_handle = 0;
  est = swr_get_out_samples(hs->u.swr.ctx, in_samples);
  if (est < 0) {
    return est;
  }
  if (est == 0) {
    return 0;
  }
  id = mbt_wasm_frame_new();
  if (id < 0) {
    return id;
  }
  out = g_slots[id].u.frame;
  ret = av_channel_layout_from_mask(&out->ch_layout, hs->u.swr.out_layout);
  if (ret < 0) {
    mbt_slot_close(&g_slots[id]);
    return ret;
  }
  out->format = hs->u.swr.out_fmt;
  out->sample_rate = hs->u.swr.out_rate;
  out->nb_samples = est;
  ret = av_frame_get_buffer(out, 0);
  if (ret < 0) {
    mbt_slot_close(&g_slots[id]);
    return ret;
  }
  ret = swr_convert_frame(hs->u.swr.ctx, out, in);
  if (ret < 0) {
    mbt_slot_close(&g_slots[id]);
    return ret;
  }
  if (out->nb_samples <= 0) {
    mbt_slot_close(&g_slots[id]);
    return 0;
  }
  g_last_handle = id;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_swresample_convert(int32_t ctx_h, int32_t src_h) {
  mbt_slot *hs = mbt_ht_get(ctx_h, MBT_KIND_SWR);
  mbt_slot *fs = mbt_ht_get(src_h, MBT_KIND_FRAME);
  if (hs == NULL || hs->u.swr.ctx == NULL || fs == NULL ||
      fs->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  return mbt_swr_convert_impl(hs, fs->u.frame);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_swresample_flush(int32_t ctx_h) {
  mbt_slot *hs = mbt_ht_get(ctx_h, MBT_KIND_SWR);
  if (hs == NULL || hs->u.swr.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  return mbt_swr_convert_impl(hs, NULL);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_swresample_get_delay(int32_t ctx_h, int32_t base_lo,
                                      int32_t base_hi) {
  mbt_slot *hs = mbt_ht_get(ctx_h, MBT_KIND_SWR);
  int64_t base = mbt_join_i64(base_lo, base_hi);
  if (hs == NULL || hs->u.swr.ctx == NULL) {
    mbt_store_i64(0);
    return AVERROR(EINVAL);
  }
  if (base == 0) {
    base = 1;
  }
  mbt_store_i64(swr_get_delay(hs->u.swr.ctx, base));
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_swresample_get_out_samples(int32_t ctx_h, int32_t in_samples) {
  mbt_slot *hs = mbt_ht_get(ctx_h, MBT_KIND_SWR);
  if (hs == NULL || hs->u.swr.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  return swr_get_out_samples(hs->u.swr.ctx, in_samples);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_swresample_prepare_audio_frame(int32_t frame_h,
                                                int32_t layout_lo,
                                                int32_t layout_hi) {
  mbt_slot *fs = mbt_ht_get(frame_h, MBT_KIND_FRAME);
  uint64_t mask;
  int ret;
  if (fs == NULL || fs->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  if (fs->u.frame->buf[0] != NULL) {
    av_frame_unref(fs->u.frame);
  }
  av_channel_layout_uninit(&fs->u.frame->ch_layout);
  mask = (uint64_t)mbt_join_i64(layout_lo, layout_hi);
  ret = av_channel_layout_from_mask(&fs->u.frame->ch_layout, mask);
  if (ret < 0) {
    return ret;
  }
  ret = av_frame_get_buffer(fs->u.frame, 0);
  if (ret < 0) {
    return ret;
  }
  if (fs->u.frame->nb_samples > 0) {
    av_samples_set_silence(fs->u.frame->data, 0, fs->u.frame->nb_samples,
                           fs->u.frame->ch_layout.nb_channels,
                           (enum AVSampleFormat)fs->u.frame->format);
  }
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_swresample_free(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_SWR);
  if (s == NULL) {
    return 0;
  }
  mbt_slot_close(s);
  return 0;
}

/* ------------------------------------------------------------------ */
/* AvFilter                                                            */
/* ------------------------------------------------------------------ */

static AVFilterGraph *mbt_filter_graph_ptr(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FILTER);
  if (s == NULL) {
    return NULL;
  }
  return s->u.filter.graph;
}

static AVFilterContext *mbt_filter_lookup(int32_t handle, const char *name,
                                          int32_t len) {
  AVFilterGraph *g = mbt_filter_graph_ptr(handle);
  char buf[256];
  if (g == NULL) {
    return NULL;
  }
  if (mbt_copy_cstr(buf, sizeof(buf), name, len) < 0) {
    return NULL;
  }
  return avfilter_graph_get_filter(g, buf);
}

EMSCRIPTEN_KEEPALIVE
uint32_t mbt_wasm_avfilter_version(void) { return avfilter_version(); }

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avfilter_configuration(void) {
  return avfilter_configuration();
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avfilter_license(void) { return avfilter_license(); }

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_find_by_name(const char *name, int32_t len) {
  char buf[256];
  if (mbt_copy_cstr(buf, sizeof(buf), name, len) < 0) {
    return 0;
  }
  return avfilter_get_by_name(buf) != NULL ? 1 : 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_graph_new(void) {
  AVFilterGraph *g = avfilter_graph_alloc();
  int32_t id;
  if (g == NULL) {
    return AVERROR(ENOMEM);
  }
  id = mbt_ht_alloc(MBT_KIND_FILTER);
  if (id == 0) {
    avfilter_graph_free(&g);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.filter.graph = g;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_graph_close(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FILTER);
  if (s == NULL) {
    return 0;
  }
  mbt_slot_close(s);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_graph_create_filter(int32_t graph_h,
                                              const char *filter_name,
                                              int32_t filter_len,
                                              const char *inst_name,
                                              int32_t inst_len,
                                              const char *args,
                                              int32_t args_len) {
  AVFilterGraph *graph = mbt_filter_graph_ptr(graph_h);
  char fname[256];
  char iname[256];
  char astr[1024];
  const AVFilter *filt;
  AVFilterContext *ctx;
  const char *init_args = NULL;
  int ret;
  if (graph == NULL) {
    return AVERROR(EINVAL);
  }
  if (mbt_copy_cstr(fname, sizeof(fname), filter_name, filter_len) < 0 ||
      mbt_copy_cstr(iname, sizeof(iname), inst_name, inst_len) < 0) {
    return AVERROR(EINVAL);
  }
  if (args != NULL && args_len > 0) {
    if (mbt_copy_cstr(astr, sizeof(astr), args, args_len) < 0) {
      return AVERROR(EINVAL);
    }
    init_args = astr;
  }
  filt = avfilter_get_by_name(fname);
  if (filt == NULL) {
    return AVERROR(ENOENT);
  }
  ctx = avfilter_graph_alloc_filter(graph, filt, iname);
  if (ctx == NULL) {
    return AVERROR(ENOMEM);
  }
  ret = avfilter_init_str(ctx, init_args);
  if (ret < 0) {
    avfilter_free(ctx);
    return (int32_t)ret;
  }
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_graph_create_abuffer(int32_t graph_h,
                                               const char *inst_name,
                                               int32_t inst_len,
                                               int32_t sample_rate,
                                               int32_t sample_fmt,
                                               int32_t layout_lo,
                                               int32_t layout_hi,
                                               int32_t tb_num, int32_t tb_den) {
  AVFilterGraph *graph = mbt_filter_graph_ptr(graph_h);
  uint64_t layout_mask = (uint64_t)mbt_join_i64(layout_lo, layout_hi);
  char iname[256];
  AVChannelLayout ch;
  char layout[64];
  const AVFilter *filt;
  const char *fmt_name;
  char args_new[256];
  char args_old[256];
  const char *attempts[2];
  int nch;
  int ret;
  int last = AVERROR(EINVAL);
  int i;
  if (graph == NULL || sample_rate <= 0 || sample_fmt < 0 || layout_mask == 0 ||
      tb_den == 0) {
    return AVERROR(EINVAL);
  }
  if (mbt_copy_cstr(iname, sizeof(iname), inst_name, inst_len) < 0) {
    return AVERROR(EINVAL);
  }
  filt = avfilter_get_by_name("abuffer");
  if (filt == NULL) {
    return AVERROR(ENOENT);
  }
  memset(&ch, 0, sizeof(ch));
  ret = av_channel_layout_from_mask(&ch, layout_mask);
  if (ret < 0) {
    return (int32_t)ret;
  }
  ret = av_channel_layout_describe(&ch, layout, sizeof(layout));
  nch = ch.nb_channels;
  av_channel_layout_uninit(&ch);
  if (ret < 0) {
    return (int32_t)ret;
  }
  fmt_name = av_get_sample_fmt_name((enum AVSampleFormat)sample_fmt);
  if (fmt_name == NULL) {
    return AVERROR(EINVAL);
  }
  snprintf(args_new, sizeof(args_new),
           "time_base=%d/%d:sample_rate=%d:sample_fmt=%s:ch_layout=%s",
           (int)tb_num, (int)tb_den, (int)sample_rate, fmt_name, layout);
  snprintf(args_old, sizeof(args_old),
           "time_base=%d/%d:sample_rate=%d:sample_fmt=%s:channel_layout=%s:"
           "channels=%d",
           (int)tb_num, (int)tb_den, (int)sample_rate, fmt_name, layout, nch);
  /* 6.1 accepts `channel_layout` and ignores unknown `ch_layout`. */
  attempts[0] = args_old;
  attempts[1] = args_new;
  for (i = 0; i < 2; i++) {
    AVFilterContext *ctx = avfilter_graph_alloc_filter(graph, filt, iname);
    if (ctx == NULL) {
      last = AVERROR(ENOMEM);
      break;
    }
    last = avfilter_init_str(ctx, attempts[i]);
    if (last >= 0) {
      return 0;
    }
    avfilter_free(ctx);
  }
  return (int32_t)last;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_graph_has_filter(int32_t graph_h, const char *name,
                                           int32_t len) {
  return mbt_filter_lookup(graph_h, name, len) != NULL ? 1 : 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_graph_parse_ptr(int32_t graph_h, const char *filters,
                                          int32_t filters_len,
                                          const char *src_name, int32_t src_len,
                                          const char *sink_name,
                                          int32_t sink_len) {
  AVFilterGraph *graph = mbt_filter_graph_ptr(graph_h);
  AVFilterContext *src;
  AVFilterContext *sink;
  char desc[2048];
  AVFilterInOut *outputs;
  AVFilterInOut *inputs;
  int ret;
  if (graph == NULL) {
    return AVERROR(EINVAL);
  }
  src = mbt_filter_lookup(graph_h, src_name, src_len);
  sink = mbt_filter_lookup(graph_h, sink_name, sink_len);
  if (src == NULL || sink == NULL) {
    return AVERROR(ENOENT);
  }
  if (mbt_copy_cstr(desc, sizeof(desc), filters, filters_len) < 0) {
    return AVERROR(EINVAL);
  }
  outputs = avfilter_inout_alloc();
  inputs = avfilter_inout_alloc();
  if (outputs == NULL || inputs == NULL) {
    avfilter_inout_free(&outputs);
    avfilter_inout_free(&inputs);
    return AVERROR(ENOMEM);
  }
  outputs->name = av_strdup(src->name);
  outputs->filter_ctx = src;
  outputs->pad_idx = 0;
  outputs->next = NULL;
  inputs->name = av_strdup(sink->name);
  inputs->filter_ctx = sink;
  inputs->pad_idx = 0;
  inputs->next = NULL;
  if (outputs->name == NULL || inputs->name == NULL) {
    avfilter_inout_free(&inputs);
    avfilter_inout_free(&outputs);
    return AVERROR(ENOMEM);
  }
  ret = avfilter_graph_parse_ptr(graph, desc, &inputs, &outputs, NULL);
  avfilter_inout_free(&inputs);
  avfilter_inout_free(&outputs);
  return (int32_t)ret;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_graph_parse_ptr_complete(int32_t graph_h,
                                                   const char *filters,
                                                   int32_t len) {
  AVFilterGraph *graph = mbt_filter_graph_ptr(graph_h);
  char desc[2048];
  int ret;
  if (graph == NULL) {
    return AVERROR(EINVAL);
  }
  if (mbt_copy_cstr(desc, sizeof(desc), filters, len) < 0) {
    return AVERROR(EINVAL);
  }
  ret = avfilter_graph_parse_ptr(graph, desc, NULL, NULL, NULL);
  return (int32_t)ret;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_graph_parse2(int32_t graph_h, const char *filters,
                                       int32_t len) {
  AVFilterGraph *graph = mbt_filter_graph_ptr(graph_h);
  char desc[2048];
  AVFilterInOut *inputs = NULL;
  AVFilterInOut *outputs = NULL;
  int ret;
  if (graph == NULL) {
    return AVERROR(EINVAL);
  }
  if (mbt_copy_cstr(desc, sizeof(desc), filters, len) < 0) {
    return AVERROR(EINVAL);
  }
  ret = avfilter_graph_parse2(graph, desc, &inputs, &outputs);
  avfilter_inout_free(&inputs);
  avfilter_inout_free(&outputs);
  return (int32_t)ret;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_graph_config(int32_t graph_h) {
  AVFilterGraph *graph = mbt_filter_graph_ptr(graph_h);
  if (graph == NULL) {
    return AVERROR(EINVAL);
  }
  return (int32_t)avfilter_graph_config(graph, NULL);
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avfilter_graph_dump(int32_t graph_h) {
  AVFilterGraph *graph = mbt_filter_graph_ptr(graph_h);
  char *s;
  const char *out;
  if (graph == NULL) {
    return mbt_store_str("");
  }
  s = avfilter_graph_dump(graph, NULL);
  out = mbt_store_str(s);
  av_free(s);
  return out;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_graph_nb_filters(int32_t graph_h) {
  AVFilterGraph *graph = mbt_filter_graph_ptr(graph_h);
  if (graph == NULL) {
    return 0;
  }
  return (int32_t)graph->nb_filters;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_link(int32_t src_graph_h, const char *src_name,
                               int32_t src_len, int32_t src_pad,
                               int32_t dst_graph_h, const char *dst_name,
                               int32_t dst_len, int32_t dst_pad) {
  AVFilterGraph *sg = mbt_filter_graph_ptr(src_graph_h);
  AVFilterGraph *dg = mbt_filter_graph_ptr(dst_graph_h);
  AVFilterContext *src;
  AVFilterContext *dst;
  if (sg == NULL || dg == NULL || sg != dg) {
    return AVERROR(EINVAL);
  }
  if (src_pad < 0 || dst_pad < 0) {
    return AVERROR(EINVAL);
  }
  src = mbt_filter_lookup(src_graph_h, src_name, src_len);
  dst = mbt_filter_lookup(dst_graph_h, dst_name, dst_len);
  if (src == NULL || dst == NULL) {
    return AVERROR(ENOENT);
  }
  return (int32_t)avfilter_link(src, (unsigned)src_pad, dst, (unsigned)dst_pad);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_buffersrc_add_frame(int32_t graph_h, const char *name,
                                              int32_t len, int32_t frame_h,
                                              int32_t flags) {
  AVFilterContext *ctx = mbt_filter_lookup(graph_h, name, len);
  mbt_slot *fs = mbt_ht_get(frame_h, MBT_KIND_FRAME);
  if (ctx == NULL || fs == NULL || fs->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  return (int32_t)av_buffersrc_add_frame_flags(ctx, fs->u.frame, (int)flags);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_buffersrc_close(int32_t graph_h, const char *name,
                                          int32_t len) {
  AVFilterContext *ctx = mbt_filter_lookup(graph_h, name, len);
  if (ctx == NULL) {
    return AVERROR(EINVAL);
  }
  return (int32_t)av_buffersrc_close(ctx, AV_NOPTS_VALUE, 0);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_buffersink_get_frame(int32_t graph_h, const char *name,
                                               int32_t len, int32_t frame_h) {
  AVFilterContext *ctx = mbt_filter_lookup(graph_h, name, len);
  mbt_slot *fs = mbt_ht_get(frame_h, MBT_KIND_FRAME);
  if (ctx == NULL || fs == NULL || fs->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  return (int32_t)av_buffersink_get_frame(ctx, fs->u.frame);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_buffersink_set_frame_size(int32_t graph_h,
                                                    const char *name,
                                                    int32_t len, int32_t size) {
  AVFilterContext *ctx = mbt_filter_lookup(graph_h, name, len);
  if (ctx == NULL) {
    return AVERROR(EINVAL);
  }
  if (size <= 0) {
    return AVERROR(EINVAL);
  }
  av_buffersink_set_frame_size(ctx, (unsigned)size);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_buffersink_time_base(int32_t graph_h, const char *name,
                                               int32_t len) {
  AVFilterContext *ctx = mbt_filter_lookup(graph_h, name, len);
  AVRational tb;
  if (ctx == NULL) {
    mbt_store_i64(0);
    return AVERROR(EINVAL);
  }
  tb = av_buffersink_get_time_base(ctx);
  mbt_store_i64(mbt_join_i64(tb.num, tb.den));
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_buffersink_w(int32_t graph_h, const char *name,
                                       int32_t len) {
  AVFilterContext *ctx = mbt_filter_lookup(graph_h, name, len);
  if (ctx == NULL) {
    return 0;
  }
  return (int32_t)av_buffersink_get_w(ctx);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_buffersink_h(int32_t graph_h, const char *name,
                                       int32_t len) {
  AVFilterContext *ctx = mbt_filter_lookup(graph_h, name, len);
  if (ctx == NULL) {
    return 0;
  }
  return (int32_t)av_buffersink_get_h(ctx);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_buffersink_format(int32_t graph_h, const char *name,
                                            int32_t len) {
  AVFilterContext *ctx = mbt_filter_lookup(graph_h, name, len);
  if (ctx == NULL) {
    return -1;
  }
  return (int32_t)av_buffersink_get_format(ctx);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_buffersink_sample_rate(int32_t graph_h,
                                                 const char *name,
                                                 int32_t len) {
  AVFilterContext *ctx = mbt_filter_lookup(graph_h, name, len);
  if (ctx == NULL) {
    return 0;
  }
  return (int32_t)av_buffersink_get_sample_rate(ctx);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_buffersink_channels(int32_t graph_h, const char *name,
                                              int32_t len) {
  AVFilterContext *ctx = mbt_filter_lookup(graph_h, name, len);
  if (ctx == NULL) {
    return 0;
  }
#if LIBAVFILTER_VERSION_INT < AV_VERSION_INT(12, 0, 0)
  {
    int32_t nch = (int32_t)av_buffersink_get_channels(ctx);
    AVChannelLayout ch;
    memset(&ch, 0, sizeof(ch));
    if (av_buffersink_get_ch_layout(ctx, &ch) >= 0) {
      nch = (int32_t)ch.nb_channels;
      av_channel_layout_uninit(&ch);
    }
    return nch;
  }
#else
  {
    AVChannelLayout ch;
    memset(&ch, 0, sizeof(ch));
    if (av_buffersink_get_ch_layout(ctx, &ch) < 0) {
      return 0;
    }
    {
      int32_t n = (int32_t)ch.nb_channels;
      av_channel_layout_uninit(&ch);
      return n;
    }
  }
#endif
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avfilter_prepare_audio_frame(int32_t frame_h,
                                              int32_t layout_lo,
                                              int32_t layout_hi) {
  mbt_slot *fs = mbt_ht_get(frame_h, MBT_KIND_FRAME);
  uint64_t mask;
  int ret;
  if (fs == NULL || fs->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  if (fs->u.frame->buf[0] != NULL) {
    av_frame_unref(fs->u.frame);
  }
  av_channel_layout_uninit(&fs->u.frame->ch_layout);
  mask = (uint64_t)mbt_join_i64(layout_lo, layout_hi);
  if (mask == 0) {
    return AVERROR(EINVAL);
  }
  ret = av_channel_layout_from_mask(&fs->u.frame->ch_layout, mask);
  if (ret < 0) {
    return ret;
  }
  ret = av_frame_get_buffer(fs->u.frame, 0);
  if (ret < 0) {
    return ret;
  }
  if (fs->u.frame->nb_samples > 0) {
    av_samples_set_silence(fs->u.frame->data, 0, fs->u.frame->nb_samples,
                           fs->u.frame->ch_layout.nb_channels,
                           (enum AVSampleFormat)fs->u.frame->format);
  }
  return 0;
}

/* ------------------------------------------------------------------ */
/* libavdevice (AvDevice) — version / register / format enumeration   */
/* ------------------------------------------------------------------ */

enum {
  MBT_WASM_AVDEVICE_IN_AUDIO = 0,
  MBT_WASM_AVDEVICE_IN_VIDEO = 1,
  MBT_WASM_AVDEVICE_OUT_AUDIO = 2,
  MBT_WASM_AVDEVICE_OUT_VIDEO = 3
};

#if MBT_HAVE_AVDEVICE
static const AVInputFormat *mbt_wasm_avdevice_input_nth(int32_t kind,
                                                        int32_t index) {
  const AVInputFormat *(*nextfn)(const AVInputFormat *);
  const AVInputFormat *fmt;
  int32_t i;
  if (index < 0 || (kind != MBT_WASM_AVDEVICE_IN_AUDIO &&
                    kind != MBT_WASM_AVDEVICE_IN_VIDEO)) {
    return NULL;
  }
  nextfn = kind == MBT_WASM_AVDEVICE_IN_AUDIO ? av_input_audio_device_next
                                              : av_input_video_device_next;
  fmt = NULL;
  i = 0;
  while ((fmt = nextfn(fmt)) != NULL) {
    if (i == index) {
      return fmt;
    }
    i++;
  }
  return NULL;
}

static const AVOutputFormat *mbt_wasm_avdevice_output_nth(int32_t kind,
                                                          int32_t index) {
  const AVOutputFormat *(*nextfn)(const AVOutputFormat *);
  const AVOutputFormat *fmt;
  int32_t i;
  if (index < 0 || (kind != MBT_WASM_AVDEVICE_OUT_AUDIO &&
                    kind != MBT_WASM_AVDEVICE_OUT_VIDEO)) {
    return NULL;
  }
  nextfn = kind == MBT_WASM_AVDEVICE_OUT_AUDIO ? av_output_audio_device_next
                                               : av_output_video_device_next;
  fmt = NULL;
  i = 0;
  while ((fmt = nextfn(fmt)) != NULL) {
    if (i == index) {
      return fmt;
    }
    i++;
  }
  return NULL;
}

static int32_t mbt_wasm_avdevice_walk_count(int32_t kind) {
  int32_t n = 0;
  if (kind == MBT_WASM_AVDEVICE_IN_AUDIO || kind == MBT_WASM_AVDEVICE_IN_VIDEO) {
    const AVInputFormat *(*nextfn)(const AVInputFormat *) =
        kind == MBT_WASM_AVDEVICE_IN_AUDIO ? av_input_audio_device_next
                                           : av_input_video_device_next;
    const AVInputFormat *fmt = NULL;
    while ((fmt = nextfn(fmt)) != NULL) {
      n++;
    }
    return n;
  }
  if (kind == MBT_WASM_AVDEVICE_OUT_AUDIO ||
      kind == MBT_WASM_AVDEVICE_OUT_VIDEO) {
    const AVOutputFormat *(*nextfn)(const AVOutputFormat *) =
        kind == MBT_WASM_AVDEVICE_OUT_AUDIO ? av_output_audio_device_next
                                            : av_output_video_device_next;
    const AVOutputFormat *fmt = NULL;
    while ((fmt = nextfn(fmt)) != NULL) {
      n++;
    }
    return n;
  }
  return 0;
}
#endif

EMSCRIPTEN_KEEPALIVE
uint32_t mbt_wasm_avdevice_version(void) {
#if MBT_HAVE_AVDEVICE
  return avdevice_version();
#else
  return 0;
#endif
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avdevice_configuration(void) {
#if MBT_HAVE_AVDEVICE
  return avdevice_configuration();
#else
  return mbt_store_str("");
#endif
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avdevice_license(void) {
#if MBT_HAVE_AVDEVICE
  return avdevice_license();
#else
  return mbt_store_str("");
#endif
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avdevice_register_all(void) {
#if MBT_HAVE_AVDEVICE
  avdevice_register_all();
#endif
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avdevice_count(int32_t kind) {
#if MBT_HAVE_AVDEVICE
  avdevice_register_all();
  return mbt_wasm_avdevice_walk_count(kind);
#else
  (void)kind;
  return 0;
#endif
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avdevice_flags(int32_t kind, int32_t index) {
#if MBT_HAVE_AVDEVICE
  avdevice_register_all();
  if (kind == MBT_WASM_AVDEVICE_IN_AUDIO || kind == MBT_WASM_AVDEVICE_IN_VIDEO) {
    const AVInputFormat *fmt = mbt_wasm_avdevice_input_nth(kind, index);
    return fmt == NULL ? 0 : (int32_t)fmt->flags;
  }
  if (kind == MBT_WASM_AVDEVICE_OUT_AUDIO ||
      kind == MBT_WASM_AVDEVICE_OUT_VIDEO) {
    const AVOutputFormat *fmt = mbt_wasm_avdevice_output_nth(kind, index);
    return fmt == NULL ? 0 : (int32_t)fmt->flags;
  }
  return 0;
#else
  (void)kind;
  (void)index;
  return 0;
#endif
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avdevice_name(int32_t kind, int32_t index) {
#if MBT_HAVE_AVDEVICE
  avdevice_register_all();
  if (kind == MBT_WASM_AVDEVICE_IN_AUDIO || kind == MBT_WASM_AVDEVICE_IN_VIDEO) {
    const AVInputFormat *fmt = mbt_wasm_avdevice_input_nth(kind, index);
    return mbt_store_str(fmt == NULL ? NULL : fmt->name);
  }
  if (kind == MBT_WASM_AVDEVICE_OUT_AUDIO ||
      kind == MBT_WASM_AVDEVICE_OUT_VIDEO) {
    const AVOutputFormat *fmt = mbt_wasm_avdevice_output_nth(kind, index);
    return mbt_store_str(fmt == NULL ? NULL : fmt->name);
  }
  return mbt_store_str("");
#else
  (void)kind;
  (void)index;
  return mbt_store_str("");
#endif
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avdevice_long_name(int32_t kind, int32_t index) {
#if MBT_HAVE_AVDEVICE
  avdevice_register_all();
  if (kind == MBT_WASM_AVDEVICE_IN_AUDIO || kind == MBT_WASM_AVDEVICE_IN_VIDEO) {
    const AVInputFormat *fmt = mbt_wasm_avdevice_input_nth(kind, index);
    return mbt_store_str(fmt == NULL ? NULL : fmt->long_name);
  }
  if (kind == MBT_WASM_AVDEVICE_OUT_AUDIO ||
      kind == MBT_WASM_AVDEVICE_OUT_VIDEO) {
    const AVOutputFormat *fmt = mbt_wasm_avdevice_output_nth(kind, index);
    return mbt_store_str(fmt == NULL ? NULL : fmt->long_name);
  }
  return mbt_store_str("");
#else
  (void)kind;
  (void)index;
  return mbt_store_str("");
#endif
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_open_input_path(const char *path, int32_t len) {
  char url[1024];
  AVFormatContext *ctx = NULL;
  int rc;
  int32_t id;
  if (mbt_copy_cstr(url, sizeof(url), path, len) < 0 || url[0] == '\0') {
    return AVERROR(EINVAL);
  }
  rc = avformat_open_input(&ctx, url, NULL, NULL);
  if (rc < 0) {
    return rc;
  }
  rc = avformat_find_stream_info(ctx, NULL);
  if (rc < 0) {
    avformat_close_input(&ctx);
    return rc;
  }
  id = mbt_ht_alloc(MBT_KIND_FMT_IN);
  if (id == 0) {
    avformat_close_input(&ctx);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.fmt_in.ctx = ctx;
  g_slots[id].u.fmt_in.avio = NULL;
  g_slots[id].u.fmt_in.mem = NULL;
  g_slots[id].u.fmt_in.timeout_us = 0;
  g_slots[id].u.fmt_in.start_us = 0;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_open_output_path(const char *path, int32_t path_len,
                                  const char *format_name, int32_t format_len) {
  char url[1024];
  char fname[128];
  const char *fmt = NULL;
  AVFormatContext *ctx = NULL;
  int rc;
  int32_t id;
  if (mbt_copy_cstr(url, sizeof(url), path, path_len) < 0 || url[0] == '\0') {
    return AVERROR(EINVAL);
  }
  if (format_name != NULL && format_len > 0) {
    if (mbt_copy_cstr(fname, sizeof(fname), format_name, format_len) < 0) {
      return AVERROR(EINVAL);
    }
    if (fname[0] != '\0') {
      fmt = fname;
    }
  }
  rc = avformat_alloc_output_context2(&ctx, NULL, fmt, url);
  if (rc < 0 || ctx == NULL) {
    return rc < 0 ? rc : AVERROR(ENOMEM);
  }
  if (!(ctx->oformat->flags & AVFMT_NOFILE)) {
    rc = avio_open(&ctx->pb, url, AVIO_FLAG_WRITE);
    if (rc < 0) {
      avformat_free_context(ctx);
      return rc;
    }
  }
  id = mbt_ht_alloc(MBT_KIND_FMT_OUT);
  if (id == 0) {
    if (ctx->pb != NULL && ctx->oformat != NULL &&
        !(ctx->oformat->flags & AVFMT_NOFILE)) {
      avio_closep(&ctx->pb);
    }
    avformat_free_context(ctx);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.fmt_out.ctx = ctx;
  g_slots[id].u.fmt_out.is_memory = 0;
  g_slots[id].u.fmt_out.header_written = 0;
  g_slots[id].u.fmt_out.trailer_written = 0;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_set_timeout_ms(int32_t handle, int32_t ms_lo, int32_t ms_hi) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  int64_t timeout_ms = mbt_join_i64(ms_lo, ms_hi);
  if (s == NULL || s->u.fmt_in.ctx == NULL || timeout_ms < 0) {
    return AVERROR(EINVAL);
  }
  s->u.fmt_in.timeout_us = timeout_ms * 1000;
  s->u.fmt_in.start_us = av_gettime_relative();
  s->u.fmt_in.ctx->interrupt_callback.callback = mbt_wasm_interrupt_cb;
  s->u.fmt_in.ctx->interrupt_callback.opaque = (void *)(intptr_t)handle;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_bsf_exists(const char *name, int32_t len) {
  char nbuf[128];
  if (mbt_copy_cstr(nbuf, sizeof(nbuf), name, len) < 0 || nbuf[0] == '\0') {
    return 0;
  }
  return av_bsf_get_by_name(nbuf) != NULL ? 1 : 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_bsf_new(const char *name, int32_t len) {
  char nbuf[128];
  const AVBitStreamFilter *filter;
  AVBSFContext *ctx = NULL;
  int rc;
  int32_t id;
  if (mbt_copy_cstr(nbuf, sizeof(nbuf), name, len) < 0 || nbuf[0] == '\0') {
    return AVERROR(EINVAL);
  }
  filter = av_bsf_get_by_name(nbuf);
  if (filter == NULL) {
    return AVERROR_BSF_NOT_FOUND;
  }
  rc = av_bsf_alloc(filter, &ctx);
  if (rc < 0 || ctx == NULL) {
    return rc < 0 ? rc : AVERROR(ENOMEM);
  }
  id = mbt_ht_alloc(MBT_KIND_BSF);
  if (id == 0) {
    av_bsf_free(&ctx);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.bsf.ctx = ctx;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_bsf_set_par_in(int32_t handle, int32_t codec_id, int32_t width,
                                int32_t height, int32_t format,
                                const uint8_t *extra, int32_t extra_len) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_BSF);
  AVCodecParameters *par;
  if (s == NULL || s->u.bsf.ctx == NULL || s->u.bsf.ctx->par_in == NULL ||
      extra_len < 0) {
    return AVERROR(EINVAL);
  }
  par = s->u.bsf.ctx->par_in;
  par->codec_id = (enum AVCodecID)codec_id;
  par->codec_type = avcodec_get_type((enum AVCodecID)codec_id);
  par->width = width;
  par->height = height;
  par->format = format;
  av_freep(&par->extradata);
  par->extradata_size = 0;
  if (extra_len > 0 && extra != NULL) {
    uint8_t *buf =
        (uint8_t *)av_mallocz((size_t)extra_len + AV_INPUT_BUFFER_PADDING_SIZE);
    if (buf == NULL) {
      return AVERROR(ENOMEM);
    }
    memcpy(buf, extra, (size_t)extra_len);
    par->extradata = buf;
    par->extradata_size = extra_len;
  }
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_bsf_init(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_BSF);
  if (s == NULL || s->u.bsf.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  return av_bsf_init(s->u.bsf.ctx);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_bsf_send_packet(int32_t handle, int32_t pkt_h) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_BSF);
  mbt_slot *ps;
  AVPacket *dup;
  int rc;
  if (s == NULL || s->u.bsf.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  if (pkt_h == 0) {
    return av_bsf_send_packet(s->u.bsf.ctx, NULL);
  }
  ps = mbt_ht_get(pkt_h, MBT_KIND_PACKET);
  if (ps == NULL || ps->u.pkt == NULL) {
    return AVERROR(EINVAL);
  }
  dup = av_packet_clone(ps->u.pkt);
  if (dup == NULL) {
    return AVERROR(ENOMEM);
  }
  rc = av_bsf_send_packet(s->u.bsf.ctx, dup);
  av_packet_free(&dup);
  return rc;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_bsf_receive_packet(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_BSF);
  int32_t id;
  int rc;
  g_last_handle = 0;
  if (s == NULL || s->u.bsf.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  id = mbt_wasm_packet_new();
  if (id < 0) {
    return id;
  }
  rc = av_bsf_receive_packet(s->u.bsf.ctx, g_slots[id].u.pkt);
  if (rc < 0) {
    mbt_slot_close(&g_slots[id]);
    return rc;
  }
  g_last_handle = id;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_bsf_flush(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_BSF);
  if (s == NULL || s->u.bsf.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  av_bsf_flush(s->u.bsf.ctx);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_bsf_close(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_BSF);
  if (s == NULL) {
    return 0;
  }
  mbt_slot_close(s);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_hwdevice_find_type_by_name(const char *name, int32_t len) {
  char nbuf[64];
  if (mbt_copy_cstr(nbuf, sizeof(nbuf), name, len) < 0 || nbuf[0] == '\0') {
    return (int32_t)AV_HWDEVICE_TYPE_NONE;
  }
  return (int32_t)av_hwdevice_find_type_by_name(nbuf);
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_hwdevice_get_type_name(int32_t type) {
  const char *name =
      av_hwdevice_get_type_name((enum AVHWDeviceType)type);
  return mbt_store_str(name == NULL ? "" : name);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_hwdevice_iterate_types(int32_t prev) {
  return (int32_t)av_hwdevice_iterate_types((enum AVHWDeviceType)prev);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_hwdevice_create(int32_t type, const char *device,
                                 int32_t device_len) {
  char dbuf[256];
  const char *dev = NULL;
  AVBufferRef *ref = NULL;
  int rc;
  int32_t id;
  if (type <= 0) {
    return AVERROR(EINVAL);
  }
  if (device != NULL && device_len > 0) {
    if (mbt_copy_cstr(dbuf, sizeof(dbuf), device, device_len) < 0) {
      return AVERROR(EINVAL);
    }
    if (dbuf[0] != '\0') {
      dev = dbuf;
    }
  }
  rc = av_hwdevice_ctx_create(&ref, (enum AVHWDeviceType)type, dev, NULL, 0);
  if (rc < 0) {
    return rc;
  }
  id = mbt_ht_alloc(MBT_KIND_HWDEVICE);
  if (id == 0) {
    av_buffer_unref(&ref);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.hwdevice.ref = ref;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_hwdevice_close(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_HWDEVICE);
  if (s == NULL) {
    return 0;
  }
  mbt_slot_close(s);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
void mbt_wasm_handles_reset(void) {
  int32_t i;
  for (i = 1; i < g_cap; i++) {
    if (g_slots[i].kind != MBT_KIND_NONE) {
      mbt_slot_close(&g_slots[i]);
    }
  }
  free(g_slots);
  g_slots = NULL;
  g_cap = 0;
  g_last_handle = 0;
  g_last_i64 = 0;
  g_str[0] = '\0';
  mbt_blob_clear();
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_handles_live(void) {
  int32_t i;
  int32_t count = 0;
  for (i = 1; i < g_cap; i++) {
    if (g_slots[i].kind != MBT_KIND_NONE) {
      count++;
    }
  }
  return count;
}

/* ------------------------------------------------------------------ */
/* Metadata (AVDictionary tags) for mux output and demux input         */
/* ------------------------------------------------------------------ */

static int32_t mbt_dict_set_kv_wasm(AVDictionary **dict, const char *key,
                                    int32_t key_len, const char *value,
                                    int32_t value_len) {
  char kbuf[256];
  char vbuf[1024];
  int rc = mbt_copy_cstr(kbuf, sizeof(kbuf), key, key_len);
  if (rc < 0 || kbuf[0] == '\0') {
    return AVERROR(EINVAL);
  }
  rc = mbt_copy_cstr(vbuf, sizeof(vbuf), value, value_len);
  if (rc < 0) {
    return rc;
  }
  return av_dict_set(dict, kbuf, vbuf, 0);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_output_set_metadata(int32_t handle, const char *key,
                                         int32_t key_len, const char *value,
                                         int32_t value_len) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  if (s == NULL || s->u.fmt_out.ctx == NULL) {
    return AVERROR(EINVAL);
  }
  return mbt_dict_set_kv_wasm(&s->u.fmt_out.ctx->metadata, key, key_len, value,
                              value_len);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_output_set_stream_metadata(int32_t handle, int32_t index,
                                                const char *key,
                                                int32_t key_len,
                                                const char *value,
                                                int32_t value_len) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVStream *st = s == NULL ? NULL : mbt_stream(s->u.fmt_out.ctx, index);
  if (st == NULL) {
    return AVERROR(EINVAL);
  }
  return mbt_dict_set_kv_wasm(&st->metadata, key, key_len, value, value_len);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_metadata_count(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVFormatContext *ctx = s == NULL ? NULL : s->u.fmt_in.ctx;
  if (ctx == NULL || ctx->metadata == NULL) {
    return 0;
  }
  return av_dict_count(ctx->metadata);
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_fmt_metadata_key(int32_t handle, int32_t n) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVFormatContext *ctx = s == NULL ? NULL : s->u.fmt_in.ctx;
  const AVDictionaryEntry *e =
      ctx == NULL ? NULL : mbt_dict_nth(ctx->metadata, n);
  return mbt_store_str(e == NULL ? "" : e->key);
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_fmt_metadata_value(int32_t handle, int32_t n) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVFormatContext *ctx = s == NULL ? NULL : s->u.fmt_in.ctx;
  const AVDictionaryEntry *e =
      ctx == NULL ? NULL : mbt_dict_nth(ctx->metadata, n);
  return mbt_store_str(e == NULL || e->value == NULL ? "" : e->value);
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_fmt_metadata_get(int32_t handle, const char *key,
                                      int32_t key_len) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVFormatContext *ctx = s == NULL ? NULL : s->u.fmt_in.ctx;
  char kbuf[256];
  const AVDictionaryEntry *e;
  if (ctx == NULL || ctx->metadata == NULL ||
      mbt_copy_cstr(kbuf, sizeof(kbuf), key, key_len) < 0) {
    return mbt_store_str("");
  }
  e = av_dict_get(ctx->metadata, kbuf, NULL, 0);
  return mbt_store_str(e == NULL || e->value == NULL ? "" : e->value);
}

/* ------------------------------------------------------------------ */
/* HwFramesContext + Frame HW transfer + CodecContext threading / HW   */
/* ------------------------------------------------------------------ */

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_hwframes_create(int32_t dev_handle, int32_t format,
                                 int32_t sw_format, int32_t width,
                                 int32_t height, int32_t initial_pool_size) {
  mbt_slot *ds = mbt_ht_get(dev_handle, MBT_KIND_HWDEVICE);
  AVBufferRef *fref = NULL;
  AVHWFramesContext *fctx = NULL;
  int rc;
  int32_t id;
  if (ds == NULL || ds->u.hwdevice.ref == NULL || format < 0 || sw_format < 0 ||
      width <= 0 || height <= 0 || initial_pool_size < 0) {
    return AVERROR(EINVAL);
  }
  fref = av_hwframe_ctx_alloc(ds->u.hwdevice.ref);
  if (fref == NULL) {
    return AVERROR(ENOMEM);
  }
  fctx = (AVHWFramesContext *)fref->data;
  fctx->format = (enum AVPixelFormat)format;
  fctx->sw_format = (enum AVPixelFormat)sw_format;
  fctx->width = width;
  fctx->height = height;
  fctx->initial_pool_size = initial_pool_size;
  rc = av_hwframe_ctx_init(fref);
  if (rc < 0) {
    av_buffer_unref(&fref);
    return rc;
  }
  id = mbt_ht_alloc(MBT_KIND_HWFRAMES);
  if (id == 0) {
    av_buffer_unref(&fref);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.hwframes.ref = fref;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_hwframes_get_buffer(int32_t frames_handle,
                                     int32_t frame_handle) {
  mbt_slot *fs = mbt_ht_get(frames_handle, MBT_KIND_HWFRAMES);
  mbt_slot *fr = mbt_ht_get(frame_handle, MBT_KIND_FRAME);
  if (fs == NULL || fs->u.hwframes.ref == NULL || fr == NULL ||
      fr->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  return av_hwframe_get_buffer(fs->u.hwframes.ref, fr->u.frame, 0);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_hwframes_format(int32_t handle) {
  mbt_slot *fs = mbt_ht_get(handle, MBT_KIND_HWFRAMES);
  if (fs == NULL || fs->u.hwframes.ref == NULL ||
      fs->u.hwframes.ref->data == NULL) {
    return (int32_t)AV_PIX_FMT_NONE;
  }
  return (int32_t)((AVHWFramesContext *)fs->u.hwframes.ref->data)->format;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_hwframes_sw_format(int32_t handle) {
  mbt_slot *fs = mbt_ht_get(handle, MBT_KIND_HWFRAMES);
  if (fs == NULL || fs->u.hwframes.ref == NULL ||
      fs->u.hwframes.ref->data == NULL) {
    return (int32_t)AV_PIX_FMT_NONE;
  }
  return (int32_t)((AVHWFramesContext *)fs->u.hwframes.ref->data)->sw_format;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_hwframes_width(int32_t handle) {
  mbt_slot *fs = mbt_ht_get(handle, MBT_KIND_HWFRAMES);
  if (fs == NULL || fs->u.hwframes.ref == NULL ||
      fs->u.hwframes.ref->data == NULL) {
    return 0;
  }
  return ((AVHWFramesContext *)fs->u.hwframes.ref->data)->width;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_hwframes_height(int32_t handle) {
  mbt_slot *fs = mbt_ht_get(handle, MBT_KIND_HWFRAMES);
  if (fs == NULL || fs->u.hwframes.ref == NULL ||
      fs->u.hwframes.ref->data == NULL) {
    return 0;
  }
  return ((AVHWFramesContext *)fs->u.hwframes.ref->data)->height;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_hwframes_close(int32_t handle) {
  mbt_slot *fs = mbt_ht_get(handle, MBT_KIND_HWFRAMES);
  if (fs == NULL) {
    return 0;
  }
  mbt_slot_close(fs);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_hw_transfer_data(int32_t dst_handle, int32_t src_handle,
                                        int32_t flags) {
  mbt_slot *dst = mbt_ht_get(dst_handle, MBT_KIND_FRAME);
  mbt_slot *src = mbt_ht_get(src_handle, MBT_KIND_FRAME);
  if (dst == NULL || dst->u.frame == NULL || src == NULL ||
      src->u.frame == NULL) {
    return AVERROR(EINVAL);
  }
  return av_hwframe_transfer_data(dst->u.frame, src->u.frame, flags);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_is_hw_frame(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL) {
    return 0;
  }
  return s->u.frame->hw_frames_ctx != NULL ? 1 : 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_thread_count(int32_t handle, int32_t count) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened || count < 0) {
    return AVERROR(EINVAL);
  }
  s->u.codec.ctx->thread_count = count;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_thread_count(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL) {
    return 0;
  }
  return s->u.codec.ctx->thread_count;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_thread_type(int32_t handle, int32_t thread_type) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened ||
      thread_type < 0) {
    return AVERROR(EINVAL);
  }
  s->u.codec.ctx->thread_type = thread_type;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_thread_type(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  if (s == NULL || s->u.codec.ctx == NULL) {
    return 0;
  }
  return s->u.codec.ctx->thread_type;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_hw_device_ctx(int32_t handle, int32_t dev_handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  mbt_slot *ds = mbt_ht_get(dev_handle, MBT_KIND_HWDEVICE);
  AVBufferRef *ref;
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened || ds == NULL ||
      ds->u.hwdevice.ref == NULL) {
    return AVERROR(EINVAL);
  }
  ref = av_buffer_ref(ds->u.hwdevice.ref);
  if (ref == NULL) {
    return AVERROR(ENOMEM);
  }
  av_buffer_unref(&s->u.codec.ctx->hw_device_ctx);
  s->u.codec.ctx->hw_device_ctx = ref;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_set_hw_frames_ctx(int32_t handle,
                                           int32_t frames_handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  mbt_slot *fs = mbt_ht_get(frames_handle, MBT_KIND_HWFRAMES);
  AVBufferRef *ref;
  if (s == NULL || s->u.codec.ctx == NULL || s->u.codec.opened || fs == NULL ||
      fs->u.hwframes.ref == NULL) {
    return AVERROR(EINVAL);
  }
  ref = av_buffer_ref(fs->u.hwframes.ref);
  if (ref == NULL) {
    return AVERROR(ENOMEM);
  }
  av_buffer_unref(&s->u.codec.ctx->hw_frames_ctx);
  s->u.codec.ctx->hw_frames_ctx = ref;
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_hw_frames_ctx(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_CODEC);
  AVBufferRef *ref;
  int32_t id;
  if (s == NULL || s->u.codec.ctx == NULL ||
      s->u.codec.ctx->hw_frames_ctx == NULL) {
    return 0;
  }
  ref = av_buffer_ref(s->u.codec.ctx->hw_frames_ctx);
  if (ref == NULL) {
    return 0;
  }
  id = mbt_ht_alloc(MBT_KIND_HWFRAMES);
  if (id == 0) {
    av_buffer_unref(&ref);
    return 0;
  }
  g_slots[id].u.hwframes.ref = ref;
  return id;
}

/* ------------------------------------------------------------------ */
static void mbt_set_blob_copy(const uint8_t *data, int32_t len) {
  if (data == NULL || len <= 0) {
    mbt_blob_clear();
    return;
  }
  uint8_t *copy = (uint8_t *)av_malloc((size_t)len);
  if (copy == NULL) {
    mbt_blob_clear();
    return;
  }
  memcpy(copy, data, (size_t)len);
  mbt_blob_take(copy, len);
}

/* Frame & Packet side_data + Chapters                                 */
/* ------------------------------------------------------------------ */

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_side_data_count(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  return (s == NULL || s->u.frame == NULL) ? 0 : s->u.frame->nb_side_data;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_side_data_type_at(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  if (s == NULL || s->u.frame == NULL || index < 0 ||
      index >= s->u.frame->nb_side_data || s->u.frame->side_data[index] == NULL) {
    return -1;
  }
  return (int32_t)s->u.frame->side_data[index]->type;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_side_data_get(int32_t handle, int32_t data_type) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  AVFrameSideData *sd;
  if (s == NULL || s->u.frame == NULL) {
    return 0;
  }
  sd = av_frame_get_side_data(s->u.frame, (enum AVFrameSideDataType)data_type);
  if (sd == NULL) {
    return 0;
  }
  mbt_set_blob_copy(sd->data, (int32_t)sd->size);
  return 1;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_frame_add_side_data(int32_t handle, int32_t data_type,
                                     const uint8_t *data, int32_t len) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FRAME);
  AVFrameSideData *sd;
  if (s == NULL || s->u.frame == NULL || len < 0) {
    return AVERROR(EINVAL);
  }
  av_frame_remove_side_data(s->u.frame, (enum AVFrameSideDataType)data_type);
  sd = av_frame_new_side_data(s->u.frame, (enum AVFrameSideDataType)data_type, (size_t)len);
  if (sd == NULL) {
    return AVERROR(ENOMEM);
  }
  if (len > 0 && data != NULL) {
    memcpy(sd->data, data, (size_t)len);
  }
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_side_data_count(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  return (s == NULL || s->u.pkt == NULL) ? 0 : s->u.pkt->side_data_elems;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_side_data_type_at(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  if (s == NULL || s->u.pkt == NULL || index < 0 ||
      index >= s->u.pkt->side_data_elems) {
    return -1;
  }
  return (int32_t)s->u.pkt->side_data[index].type;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_side_data_get(int32_t handle, int32_t data_type) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  size_t sz = 0;
  uint8_t *ptr;
  if (s == NULL || s->u.pkt == NULL) {
    return 0;
  }
  ptr = av_packet_get_side_data(s->u.pkt, (enum AVPacketSideDataType)data_type, &sz);
  if (ptr == NULL) {
    return 0;
  }
  mbt_set_blob_copy(ptr, (int32_t)sz);
  return 1;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_packet_add_side_data(int32_t handle, int32_t data_type,
                                      const uint8_t *data, int32_t len) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_PACKET);
  uint8_t *dst;
  if (s == NULL || s->u.pkt == NULL || len < 0) {
    return AVERROR(EINVAL);
  }
  dst = av_packet_new_side_data(s->u.pkt, (enum AVPacketSideDataType)data_type, (size_t)len);
  if (dst == NULL) {
    return AVERROR(ENOMEM);
  }
  if (len > 0 && data != NULL) {
    memcpy(dst, data, (size_t)len);
  }
  return 0;
}

static AVChapter *mbt_wasm_chapter(int32_t handle, int32_t index) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVFormatContext *ctx = s == NULL ? NULL : s->u.fmt_in.ctx;
  if (ctx == NULL || index < 0 || (unsigned)index >= ctx->nb_chapters ||
      ctx->chapters == NULL) {
    return NULL;
  }
  return ctx->chapters[index];
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_chapter_count(int32_t handle) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_IN);
  AVFormatContext *ctx = s == NULL ? NULL : s->u.fmt_in.ctx;
  return ctx == NULL ? 0 : (int32_t)ctx->nb_chapters;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_chapter_id(int32_t handle, int32_t index) {
  AVChapter *ch = mbt_wasm_chapter(handle, index);
  mbt_store_i64(ch == NULL ? 0 : (int64_t)ch->id);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_chapter_tb_num(int32_t handle, int32_t index) {
  AVChapter *ch = mbt_wasm_chapter(handle, index);
  return ch == NULL ? 0 : ch->time_base.num;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_chapter_tb_den(int32_t handle, int32_t index) {
  AVChapter *ch = mbt_wasm_chapter(handle, index);
  return ch == NULL ? 1 : ch->time_base.den;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_chapter_start(int32_t handle, int32_t index) {
  AVChapter *ch = mbt_wasm_chapter(handle, index);
  mbt_store_i64(ch == NULL ? 0 : ch->start);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_chapter_end(int32_t handle, int32_t index) {
  AVChapter *ch = mbt_wasm_chapter(handle, index);
  mbt_store_i64(ch == NULL ? 0 : ch->end);
  return 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_chapter_metadata_count(int32_t handle, int32_t index) {
  AVChapter *ch = mbt_wasm_chapter(handle, index);
  return (ch == NULL || ch->metadata == NULL) ? 0 : av_dict_count(ch->metadata);
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_fmt_chapter_metadata_key(int32_t handle, int32_t index,
                                              int32_t n) {
  AVChapter *ch = mbt_wasm_chapter(handle, index);
  const AVDictionaryEntry *e = ch == NULL ? NULL : mbt_dict_nth(ch->metadata, n);
  return mbt_store_str(e == NULL ? "" : e->key);
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_fmt_chapter_metadata_value(int32_t handle, int32_t index,
                                                int32_t n) {
  AVChapter *ch = mbt_wasm_chapter(handle, index);
  const AVDictionaryEntry *e = ch == NULL ? NULL : mbt_dict_nth(ch->metadata, n);
  return mbt_store_str(e == NULL || e->value == NULL ? "" : e->value);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_fmt_output_add_chapter(int32_t handle, int32_t id_lo,
                                        int32_t id_hi, int32_t tb_num,
                                        int32_t tb_den, int32_t start_lo,
                                        int32_t start_hi, int32_t end_lo,
                                        int32_t end_hi, const char *title,
                                        int32_t title_len) {
  mbt_slot *s = mbt_ht_get(handle, MBT_KIND_FMT_OUT);
  AVChapter **chapters;
  AVChapter *ch;
  if (s == NULL || s->u.fmt_out.ctx == NULL || s->u.fmt_out.header_written ||
      tb_num <= 0 || tb_den <= 0) {
    return AVERROR(EINVAL);
  }
  chapters = (AVChapter **)av_realloc_array(
      s->u.fmt_out.ctx->chapters, s->u.fmt_out.ctx->nb_chapters + 1,
      sizeof(*chapters));
  if (chapters == NULL) {
    return AVERROR(ENOMEM);
  }
  s->u.fmt_out.ctx->chapters = chapters;
  ch = (AVChapter *)av_mallocz(sizeof(AVChapter));
  if (ch == NULL) {
    return AVERROR(ENOMEM);
  }
  ch->id = mbt_join_i64(id_lo, id_hi);
  ch->time_base.num = tb_num;
  ch->time_base.den = tb_den;
  ch->start = mbt_join_i64(start_lo, start_hi);
  ch->end = mbt_join_i64(end_lo, end_hi);
  if (title != NULL && title_len > 0) {
    char tbuf[256];
    if (mbt_copy_cstr(tbuf, sizeof(tbuf), title, title_len) < 0) {
      av_free(ch);
      return AVERROR(EINVAL);
    }
    int rc = av_dict_set(&ch->metadata, "title", tbuf, 0);
    if (rc < 0) {
      av_dict_free(&ch->metadata);
      av_free(ch);
      return rc;
    }
  }
  s->u.fmt_out.ctx->chapters[s->u.fmt_out.ctx->nb_chapters++] = ch;
  return 0;
}

/* ------------------------------------------------------------------ */
/* AVSubtitle decode & encode                                          */
/* ------------------------------------------------------------------ */

static void mbt_wsub_put_i32(uint8_t *p, int32_t v) {
  p[0] = (uint8_t)(v & 0xFF);
  p[1] = (uint8_t)((v >> 8) & 0xFF);
  p[2] = (uint8_t)((v >> 16) & 0xFF);
  p[3] = (uint8_t)((v >> 24) & 0xFF);
}

static void mbt_wsub_put_i64(uint8_t *p, int64_t v) {
  mbt_wsub_put_i32(p, (int32_t)(v & 0xFFFFFFFFLL));
  mbt_wsub_put_i32(p + 4, (int32_t)((v >> 32) & 0xFFFFFFFFLL));
}

static int32_t mbt_wsub_get_i32(const uint8_t *p) {
  return (int32_t)((uint32_t)p[0] | ((uint32_t)p[1] << 8) |
                   ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24));
}

static int64_t mbt_wsub_get_i64(const uint8_t *p) {
  uint64_t lo = (uint32_t)mbt_wsub_get_i32(p);
  uint64_t hi = (uint32_t)mbt_wsub_get_i32(p + 4);
  return (int64_t)((hi << 32) | lo);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_decode_subtitle(int32_t ctx_handle,
                                         int32_t pkt_handle) {
  mbt_slot *cs = mbt_ht_get(ctx_handle, MBT_KIND_CODEC);
  mbt_slot *ps = mbt_ht_get(pkt_handle, MBT_KIND_PACKET);
  AVSubtitle sub;
  int got_sub = 0;
  int rc;
  if (cs == NULL || cs->u.codec.ctx == NULL || !cs->u.codec.opened ||
      ps == NULL || ps->u.pkt == NULL) {
    return AVERROR(EINVAL);
  }
  memset(&sub, 0, sizeof(sub));
  rc = avcodec_decode_subtitle2(cs->u.codec.ctx, &sub, &got_sub, ps->u.pkt);
  if (rc < 0) {
    avsubtitle_free(&sub);
    return rc;
  }
  if (!got_sub) {
    avsubtitle_free(&sub);
    return 0;
  }
  size_t total = 24;
  for (unsigned i = 0; i < sub.num_rects; i++) {
    AVSubtitleRect *r = sub.rects[i];
    size_t tlen = (r != NULL && r->text != NULL) ? strlen(r->text) : 0;
    size_t alen = (r != NULL && r->ass != NULL) ? strlen(r->ass) : 0;
    total += 28 + tlen + alen;
  }
  uint8_t *buf = (uint8_t *)malloc(total);
  if (buf == NULL) {
    avsubtitle_free(&sub);
    return AVERROR(ENOMEM);
  }
  uint8_t *p = buf;
  mbt_wsub_put_i32(p, (int32_t)sub.format);
  mbt_wsub_put_i32(p + 4, (int32_t)sub.start_display_time);
  mbt_wsub_put_i32(p + 8, (int32_t)sub.end_display_time);
  mbt_wsub_put_i64(p + 12, sub.pts);
  mbt_wsub_put_i32(p + 20, (int32_t)sub.num_rects);
  p += 24;
  for (unsigned i = 0; i < sub.num_rects; i++) {
    AVSubtitleRect *r = sub.rects[i];
    size_t tlen = (r != NULL && r->text != NULL) ? strlen(r->text) : 0;
    size_t alen = (r != NULL && r->ass != NULL) ? strlen(r->ass) : 0;
    mbt_wsub_put_i32(p, r == NULL ? 0 : (int32_t)r->type);
    mbt_wsub_put_i32(p + 4, r == NULL ? 0 : r->x);
    mbt_wsub_put_i32(p + 8, r == NULL ? 0 : r->y);
    mbt_wsub_put_i32(p + 12, r == NULL ? 0 : r->w);
    mbt_wsub_put_i32(p + 16, r == NULL ? 0 : r->h);
    mbt_wsub_put_i32(p + 20, (int32_t)tlen);
    p += 24;
    if (tlen > 0) {
      memcpy(p, r->text, tlen);
      p += tlen;
    }
    mbt_wsub_put_i32(p, (int32_t)alen);
    p += 4;
    if (alen > 0) {
      memcpy(p, r->ass, alen);
      p += alen;
    }
  }
  avsubtitle_free(&sub);
  mbt_set_blob_copy(buf, (int32_t)total);
  free(buf);
  return 1;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_encode_subtitle(int32_t ctx_handle,
                                         const uint8_t *payload,
                                         int32_t payload_len,
                                         int32_t max_size) {
  mbt_slot *cs = mbt_ht_get(ctx_handle, MBT_KIND_CODEC);
  AVSubtitle sub;
  uint8_t *out_buf;
  int rc;
  if (cs == NULL || cs->u.codec.ctx == NULL || !cs->u.codec.opened ||
      payload == NULL || payload_len < 24 || max_size <= 0) {
    return AVERROR(EINVAL);
  }
  memset(&sub, 0, sizeof(sub));
  sub.format = (uint16_t)mbt_wsub_get_i32(payload);
  sub.start_display_time = (uint32_t)mbt_wsub_get_i32(payload + 4);
  sub.end_display_time = (uint32_t)mbt_wsub_get_i32(payload + 8);
  sub.pts = mbt_wsub_get_i64(payload + 12);
  int32_t nrects = mbt_wsub_get_i32(payload + 20);
  if (nrects < 0) {
    return AVERROR(EINVAL);
  }
  size_t off = 24;
  size_t slen = (size_t)payload_len;
  if (nrects > 0) {
    sub.rects = (AVSubtitleRect **)av_calloc((size_t)nrects, sizeof(AVSubtitleRect *));
    if (sub.rects == NULL) {
      return AVERROR(ENOMEM);
    }
    sub.num_rects = (unsigned)nrects;
    for (int32_t i = 0; i < nrects; i++) {
      if (off + 24 > slen) {
        avsubtitle_free(&sub);
        return AVERROR(EINVAL);
      }
      AVSubtitleRect *r = (AVSubtitleRect *)av_mallocz(sizeof(AVSubtitleRect));
      if (r == NULL) {
        avsubtitle_free(&sub);
        return AVERROR(ENOMEM);
      }
      sub.rects[i] = r;
      r->type = (enum AVSubtitleType)mbt_wsub_get_i32(payload + off);
      r->x = mbt_wsub_get_i32(payload + off + 4);
      r->y = mbt_wsub_get_i32(payload + off + 8);
      r->w = mbt_wsub_get_i32(payload + off + 12);
      r->h = mbt_wsub_get_i32(payload + off + 16);
      int32_t tlen = mbt_wsub_get_i32(payload + off + 20);
      off += 24;
      if (tlen < 0 || off + (size_t)tlen + 4 > slen) {
        avsubtitle_free(&sub);
        return AVERROR(EINVAL);
      }
      if (tlen > 0) {
        r->text = (char *)av_malloc((size_t)tlen + 1);
        if (r->text == NULL) {
          avsubtitle_free(&sub);
          return AVERROR(ENOMEM);
        }
        memcpy(r->text, payload + off, (size_t)tlen);
        r->text[tlen] = 0;
      }
      off += (size_t)tlen;
      int32_t alen = mbt_wsub_get_i32(payload + off);
      off += 4;
      if (alen < 0 || off + (size_t)alen > slen) {
        avsubtitle_free(&sub);
        return AVERROR(EINVAL);
      }
      if (alen > 0) {
        r->ass = (char *)av_malloc((size_t)alen + 1);
        if (r->ass == NULL) {
          avsubtitle_free(&sub);
          return AVERROR(ENOMEM);
        }
        memcpy(r->ass, payload + off, (size_t)alen);
        r->ass[alen] = 0;
      }
      off += (size_t)alen;
    }
  }
  out_buf = (uint8_t *)av_malloc((size_t)max_size);
  if (out_buf == NULL) {
    avsubtitle_free(&sub);
    return AVERROR(ENOMEM);
  }
  rc = avcodec_encode_subtitle(cs->u.codec.ctx, out_buf, max_size, &sub);
  avsubtitle_free(&sub);
  if (rc < 0) {
    av_free(out_buf);
    return rc;
  }
  mbt_set_blob_copy(out_buf, rc);
  av_free(out_buf);
  return rc;
}


/* ------------------------------------------------------------------ */
/* Streaming Custom AVIOContext callbacks (JS callback table)          */
/* ------------------------------------------------------------------ */

typedef struct {
  int32_t io_id;
  int has_seek;
} mbt_wasm_custom_io_t;

#ifdef __EMSCRIPTEN__
EM_JS(int32_t, mbt_js_io_read, (int32_t io_id, uint8_t *buf, int32_t max_bytes), {
  const m = globalThis.__mbt_ffmpeg_custom_io;
  const entry = m && m.get(io_id | 0);
  if (!entry || !entry.read) return -541478725;
  const chunk = entry.read(max_bytes | 0);
  if (!chunk || chunk.length === 0) return -541478725;
  const n = Math.min(chunk.length, max_bytes | 0);
  HEAPU8.set(chunk.subarray(0, n), buf);
  return n | 0;
});

EM_JS(int32_t, mbt_js_io_write, (int32_t io_id, const uint8_t *buf, int32_t len), {
  const m = globalThis.__mbt_ffmpeg_custom_io;
  const entry = m && m.get(io_id | 0);
  if (!entry || !entry.write) return -22;
  const chunk = HEAPU8.slice(buf, buf + (len | 0));
  return entry.write(chunk) | 0;
});

EM_JS(double, mbt_js_io_seek, (int32_t io_id, double offset, int32_t whence), {
  const m = globalThis.__mbt_ffmpeg_custom_io;
  const entry = m && m.get(io_id | 0);
  if (!entry || !entry.seek) return -38;
  const res = entry.seek(BigInt(Math.trunc(offset)), whence | 0);
  return Number(res);
});
#else
static int32_t mbt_js_io_read(int32_t io_id, uint8_t *buf, int32_t max_bytes) {
  (void)io_id; (void)buf; (void)max_bytes;
  return AVERROR(ENOSYS);
}
static int32_t mbt_js_io_write(int32_t io_id, const uint8_t *buf, int32_t len) {
  (void)io_id; (void)buf; (void)len;
  return AVERROR(ENOSYS);
}
static double mbt_js_io_seek(int32_t io_id, double offset, int32_t whence) {
  (void)io_id; (void)offset; (void)whence;
  return (double)AVERROR(ENOSYS);
}
#endif

static int mbt_wasm_custom_read(void *opaque, uint8_t *buf, int buf_size) {
  mbt_wasm_custom_io_t *c = (mbt_wasm_custom_io_t *)opaque;
  if (c == NULL || buf == NULL || buf_size <= 0) {
    return AVERROR(EINVAL);
  }
  return (int)mbt_js_io_read(c->io_id, buf, (int32_t)buf_size);
}

#if LIBAVFORMAT_VERSION_MAJOR >= 61
static int mbt_wasm_custom_write(void *opaque, const uint8_t *buf, int buf_size) {
#else
static int mbt_wasm_custom_write(void *opaque, uint8_t *buf, int buf_size) {
#endif
  mbt_wasm_custom_io_t *c = (mbt_wasm_custom_io_t *)opaque;
  if (c == NULL || buf == NULL || buf_size < 0) {
    return AVERROR(EINVAL);
  }
  return (int)mbt_js_io_write(c->io_id, buf, (int32_t)buf_size);
}

static int64_t mbt_wasm_custom_seek(void *opaque, int64_t offset, int whence) {
  mbt_wasm_custom_io_t *c = (mbt_wasm_custom_io_t *)opaque;
  if (c == NULL || !c->has_seek) {
    return AVERROR(ENOSYS);
  }
  return (int64_t)mbt_js_io_seek(c->io_id, (double)offset, (int32_t)whence);
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_open_input_custom_io(int32_t io_id, int32_t has_seek,
                                      const char *format_name,
                                      int32_t format_name_len,
                                      int32_t buffer_size) {
  if (io_id <= 0 || buffer_size <= 0) {
    return AVERROR(EINVAL);
  }
  mbt_wasm_custom_io_t *cio = (mbt_wasm_custom_io_t *)av_mallocz(sizeof(*cio));
  if (cio == NULL) {
    return AVERROR(ENOMEM);
  }
  cio->io_id = io_id;
  cio->has_seek = has_seek ? 1 : 0;
  uint8_t *avio_buf = (uint8_t *)av_malloc((size_t)buffer_size);
  if (avio_buf == NULL) {
    av_free(cio);
    return AVERROR(ENOMEM);
  }
  AVIOContext *avio = avio_alloc_context(
      avio_buf, buffer_size, 0, cio, mbt_wasm_custom_read, NULL,
      cio->has_seek ? mbt_wasm_custom_seek : NULL);
  if (avio == NULL) {
    av_free(avio_buf);
    av_free(cio);
    return AVERROR(ENOMEM);
  }
  if (!cio->has_seek) {
    avio->seekable = 0;
  }
  AVFormatContext *ctx = avformat_alloc_context();
  if (ctx == NULL) {
    av_freep(&avio->buffer);
    avio_context_free(&avio);
    av_free(cio);
    return AVERROR(ENOMEM);
  }
  ctx->pb = avio;
  ctx->flags |= AVFMT_FLAG_CUSTOM_IO;
  const AVInputFormat *ifmt = NULL;
  if (format_name != NULL && format_name_len > 0) {
    char fbuf[128];
    if (mbt_copy_cstr(fbuf, sizeof(fbuf), format_name, format_name_len) == 0 &&
        fbuf[0] != 0) {
      ifmt = av_find_input_format(fbuf);
    }
  }
  int ret = avformat_open_input(&ctx, NULL, ifmt, NULL);
  if (ret < 0) {
    av_freep(&avio->buffer);
    avio_context_free(&avio);
    av_free(cio);
    return ret;
  }
  ret = avformat_find_stream_info(ctx, NULL);
  if (ret < 0) {
    ctx->pb = NULL;
    avformat_close_input(&ctx);
    av_freep(&avio->buffer);
    avio_context_free(&avio);
    av_free(cio);
    return ret;
  }
  int32_t id = mbt_ht_alloc(MBT_KIND_FMT_IN);
  if (id == 0) {
    ctx->pb = NULL;
    avformat_close_input(&ctx);
    av_freep(&avio->buffer);
    avio_context_free(&avio);
    av_free(cio);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.fmt_in.ctx = ctx;
  g_slots[id].u.fmt_in.avio = avio;
  g_slots[id].u.fmt_in.mem = NULL;
  g_slots[id].u.fmt_in.custom_io = cio;
  return id;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_open_output_custom_io(const char *format_name,
                                       int32_t format_name_len, int32_t io_id,
                                       int32_t has_seek, int32_t buffer_size) {
  char fbuf[128];
  if (io_id <= 0 || buffer_size <= 0 || format_name == NULL ||
      format_name_len <= 0 ||
      mbt_copy_cstr(fbuf, sizeof(fbuf), format_name, format_name_len) < 0) {
    return AVERROR(EINVAL);
  }
  AVFormatContext *ctx = NULL;
  int ret = avformat_alloc_output_context2(&ctx, NULL, fbuf, NULL);
  if (ret < 0 || ctx == NULL) {
    return ret < 0 ? ret : AVERROR(ENOMEM);
  }
  mbt_wasm_custom_io_t *cio = (mbt_wasm_custom_io_t *)av_mallocz(sizeof(*cio));
  if (cio == NULL) {
    avformat_free_context(ctx);
    return AVERROR(ENOMEM);
  }
  cio->io_id = io_id;
  cio->has_seek = has_seek ? 1 : 0;
  uint8_t *avio_buf = (uint8_t *)av_malloc((size_t)buffer_size);
  if (avio_buf == NULL) {
    av_free(cio);
    avformat_free_context(ctx);
    return AVERROR(ENOMEM);
  }
  AVIOContext *avio = avio_alloc_context(
      avio_buf, buffer_size, 1, cio, NULL, mbt_wasm_custom_write,
      cio->has_seek ? mbt_wasm_custom_seek : NULL);
  if (avio == NULL) {
    av_free(avio_buf);
    av_free(cio);
    avformat_free_context(ctx);
    return AVERROR(ENOMEM);
  }
  if (!cio->has_seek) {
    avio->seekable = 0;
  }
  ctx->pb = avio;
  ctx->flags |= AVFMT_FLAG_CUSTOM_IO;
  int32_t id = mbt_ht_alloc(MBT_KIND_FMT_OUT);
  if (id == 0) {
    av_freep(&avio->buffer);
    avio_context_free(&avio);
    av_free(cio);
    avformat_free_context(ctx);
    return AVERROR(ENOMEM);
  }
  g_slots[id].u.fmt_out.ctx = ctx;
  g_slots[id].u.fmt_out.is_memory = 0;
  g_slots[id].u.fmt_out.is_custom_io = 1;
  g_slots[id].u.fmt_out.custom_io = cio;
  g_slots[id].u.fmt_out.header_written = 0;
  g_slots[id].u.fmt_out.trailer_written = 0;
  return id;
}
