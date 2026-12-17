/*
 * AvFormat glue (day-one slice) — probe-only surface.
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
