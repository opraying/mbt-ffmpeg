/*
 * AvFormat glue — probe + READ surface.
 *
 * Not-yet (recorded, deliberately unimplemented in this milestone):
 *  - Custom AVIOContext / `open_input_from_bytes`: needs an AVIO
 *    read/seek callback bridge (MoonBit upcalls) plus owner-outlives-
 *    pointer management for the foreign buffer object — a later
 *    milestone, not a plain accessor.
 *  - Muxing/output contexts (`avformat_alloc_output_context2`,
 *    `avio_open`, `av_write_header`, `av_interleaved_write_frame`,
 *    `av_write_trailer`): out of scope for the READ milestone; muxing
 *    additionally needs stream/encoder creation owned by AvCodec.
 *
 * `AVFormatContext*` ownership follows the mbt-linux GObject law:
 * the MoonBit value is a `moonbit_make_external_object` payload holding
 * the raw pointer; its finalizer calls avformat_close_input (Class A:
 * direct, non-blocking, no GIL release, no MoonBit upcall — the 4-tier
 * finalizer law in docs/ARCHITECTURE.md). It is deliberately NOT a
 * `#external` MoonBit type: that would suppress the decref that runs the
 * finalizer. Nullable results cross the ABI as the `#external`
 * NullableFormatContext pointer and are adopted in MoonBit.
 *
 * Struct fields (nb_streams, streams[i]->codecpar->codec_id, durations)
 * are read here in C, never by trusting a MoonBit-side struct layout:
 * layouts differ across FFmpeg versions and ABIs. The generator emits
 * exactly this shape of accessor for every field the overlay needs.
 *
 * Error channel: `mbt_avformat_open` writes the AVERROR code into the
 * caller-owned FixedArray[Int32] `errbuf` (index 0); no globals.
 */

#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <libavformat/avformat.h>
#include <libavcodec/avcodec.h>
#include <moonbit.h>

typedef void *moonbit_value_t;

extern moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s);
extern char *mbt_ffmpeg_path_to_cstr(moonbit_bytes_t b, char *stack_buf,
                                     size_t stack_cap, int *heap_flag,
                                     int32_t *errnum);
extern void mbt_ffmpeg_free_cstr(char *p, int heap_flag);

/* ------------------------------------------------------------------ */
/* FormatContext external-object handle                                */
/* ------------------------------------------------------------------ */

typedef struct {
  AVFormatContext *ctx;
} mbt_format_context_t;

static void mbt_format_context_finalize(void *p) {
  mbt_format_context_t *h = (mbt_format_context_t *)p;
  if (h != NULL && h->ctx != NULL) {
    avformat_close_input(&h->ctx);
    h->ctx = NULL;
  }
}

static moonbit_value_t mbt_wrap_format_context(AVFormatContext *ctx) {
  mbt_format_context_t *h = (mbt_format_context_t *)moonbit_make_external_object(
      mbt_format_context_finalize, sizeof(mbt_format_context_t));
  h->ctx = ctx;
  return (moonbit_value_t)h;
}

/* Borrowed raw pointer for accessors; NULL after close(). */
static AVFormatContext *mbt_unwrap(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  return ((mbt_format_context_t *)obj)->ctx;
}

/*
 * avformat_open_input(path, NULL, NULL). Returns a wrapped handle as an
 * opaque pointer (NULL on failure, with *errbuf[0] = AVERROR code).
 */
void *mbt_avformat_open(moonbit_bytes_t path, void *errbuf) {
  int32_t *err_slot = errbuf != NULL && Moonbit_array_length(errbuf) > 0
                          ? (int32_t *)errbuf
                          : NULL;
  char stack_buf[512];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *url = mbt_ffmpeg_path_to_cstr(path, stack_buf, sizeof(stack_buf),
                                      &heap_flag, &errnum);
  if (url == NULL) {
    if (err_slot != NULL) {
      *err_slot = errnum;
    }
    return NULL;
  }
  AVFormatContext *ctx = NULL;
  int ret = avformat_open_input(&ctx, url, NULL, NULL);
  mbt_ffmpeg_free_cstr(url, heap_flag);
  if (ret < 0) {
    if (err_slot != NULL) {
      *err_slot = ret;
    }
    /* avformat_open_input frees ctx itself on failure. */
    return NULL;
  }
  return mbt_wrap_format_context(ctx);
}

/* Explicit close: idempotent; the finalizer later sees NULL. */
void mbt_avformat_close(moonbit_value_t obj) {
  mbt_format_context_t *h = (mbt_format_context_t *)obj;
  if (h != NULL && h->ctx != NULL) {
    avformat_close_input(&h->ctx);
    h->ctx = NULL;
  }
}

int32_t mbt_ffmpeg_is_null(void *p) {
  return p == NULL ? 1 : 0;
}

/* Reinterpret a non-NULL wrapped handle for the MoonBit side. */
moonbit_value_t mbt_ffmpeg_assume_format_context(void *p) {
  return (moonbit_value_t)p;
}

int32_t mbt_avformat_find_stream_info(moonbit_value_t obj) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL) {
    return -22; /* AVERROR(EINVAL) */
  }
  return avformat_find_stream_info(ctx, NULL);
}

int32_t mbt_avformat_stream_count(moonbit_value_t obj) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  return ctx == NULL ? 0 : (int32_t)ctx->nb_streams;
}

moonbit_bytes_t mbt_avformat_stream_codec_name(moonbit_value_t obj,
                                               int32_t index) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL || index < 0 || (unsigned)index >= ctx->nb_streams ||
      ctx->streams[index] == NULL || ctx->streams[index]->codecpar == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  return mbt_ffmpeg_copy_cstring(
      avcodec_get_name(ctx->streams[index]->codecpar->codec_id));
}

/* Stream duration in AV_TIME_BASE units; AV_NOPTS_VALUE (-INT64_MIN) if
 * unknown, matching libav semantics. */
int64_t mbt_avformat_stream_duration(moonbit_value_t obj, int32_t index) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL || index < 0 || (unsigned)index >= ctx->nb_streams ||
      ctx->streams[index] == NULL) {
    return INT64_MIN;
  }
  return ctx->streams[index]->duration;
}

int64_t mbt_avformat_duration(moonbit_value_t obj) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  return ctx == NULL ? -1 : ctx->duration;
}

/*
 * codecpar->codec_id for stream `index`; -1 (no such valid id) when the
 * context/stream/codecpar is missing. The overlay bounds-checks first,
 * so -1 only surfaces for a present-but-unparsed stream.
 */
int32_t mbt_avformat_stream_codec_id(moonbit_value_t obj, int32_t index) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL || index < 0 || (unsigned)index >= ctx->nb_streams ||
      ctx->streams[index] == NULL || ctx->streams[index]->codecpar == NULL) {
    return -1;
  }
  return (int32_t)ctx->streams[index]->codecpar->codec_id;
}

/*
 * codecpar->codec_type (raw AVMEDIA_TYPE_*) for stream `index`.
 * -1000 is the internal "no such stream" sentinel only (real media
 * types are -1..AVMEDIA_TYPE_NB); a genuine AVMEDIA_TYPE_UNKNOWN (-1)
 * is returned as-is. The overlay bounds-checks first and maps the
 * sentinel to None.
 */
int32_t mbt_avformat_stream_media_type(moonbit_value_t obj, int32_t index) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL || index < 0 || (unsigned)index >= ctx->nb_streams ||
      ctx->streams[index] == NULL || ctx->streams[index]->codecpar == NULL) {
    return -1000;
  }
  return (int32_t)ctx->streams[index]->codecpar->codec_type;
}

/*
 * av_find_best_stream with automatic wanted/related selection (-1, -1).
 * The decoder out-param is requested (per the porting brief) and then
 * discarded: this accessor returns only the stream index. Note the
 * libav consequence of a non-NULL decoder_ret: streams with no
 * registered decoder are ignored, so a present-but-undecodable stream
 * yields AVERROR_DECODER_NOT_FOUND here.
 */
int32_t mbt_avformat_find_best_stream(moonbit_value_t obj,
                                      int32_t media_type) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL) {
    return -22; /* AVERROR(EINVAL) */
  }
  const AVCodec *decoder = NULL;
  int32_t idx = av_find_best_stream(ctx, (enum AVMediaType)media_type, -1,
                                    -1, &decoder, 0);
  (void)decoder;
  return idx;
}

/*
 * av_read_frame into a raw AVPacket allocated by AvCodec's
 * `mbt_avcodec_packet_new_raw` contract. Returns the raw libav code:
 * >= 0 success (packet ownership passes to AvCodec's
 * `mbt_avcodec_wrap_packet`), AVERROR_EOF at end of stream (EOF is a
 * value, not an error — the overlay maps it to None), < 0 otherwise
 * (the overlay frees the raw packet and raises FFmpegError).
 */
int32_t mbt_avformat_read_frame(moonbit_value_t obj, void *raw_pkt) {
  AVFormatContext *ctx = mbt_unwrap(obj);
  if (ctx == NULL || raw_pkt == NULL) {
    return -22; /* AVERROR(EINVAL) */
  }
  return av_read_frame(ctx, (AVPacket *)raw_pkt);
}

/* AVERROR_EOF as a plain code, so the overlay never hardcodes the tag. */
int32_t mbt_avformat_eof_code(void) {
  return AVERROR_EOF;
}

/*
 * Free a raw packet that was never wrapped (EOF/error paths in
 * `read_packet`): the packet data, if any partial frame was read, is
 * released here and the allocation is gone — no Packet handle is made.
 */
void mbt_avformat_free_raw_packet(void *raw_pkt) {
  AVPacket *pkt = (AVPacket *)raw_pkt;
  av_packet_free(&pkt);
}
