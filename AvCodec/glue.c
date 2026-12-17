/*
 * AvCodec glue — decode milestone (libavcodec).
 *
 * Handles follow the AvFormat/glue.c pattern exactly: the MoonBit value
 * is a `moonbit_make_external_object` payload holding the raw pointer,
 * with a Class-A finalizer (direct, non-blocking, no MoonBit upcall),
 * an explicit idempotent close entry point that nulls the slot, and
 * nullable C results adopted in MoonBit (`None` iff NULL). Struct
 * fields (codec name/id, packet pts/dts/size/flags, context codec_id)
 * are read here in C, never via a MoonBit-side struct layout.
 *
 * Ownership:
 *  - `const AVCodec*` is BORROWED (libavcodec-owned, static): the Codec
 *    handle's finalizer is a NO-OP — a codec is never freed.
 *  - `AVCodecContext*` is OWNED (`avcodec_alloc_context3` /
 *    `avcodec_free_context` in the finalizer). The handle struct also
 *    carries an `opened` flag (set only by a successful
 *    `avcodec_open2`): send/receive before open fail cleanly with
 *    `AVERROR(EINVAL)` instead of invoking undefined libav behavior.
 *  - `AVPacket*` is OWNED (`av_packet_alloc` / `av_packet_free` in the
 *    finalizer; `av_packet_unref` releases the payload but keeps the
 *    allocation).
 *
 * Error channel for receive: `mbt_avcodec_receive_frame` returns the
 * raw libav return code directly (`>= 0` success, `AVERROR(EAGAIN)` =
 * would-block, `AVERROR_EOF` = drained after flush, other `< 0` =
 * real error, `AVERROR(EINVAL)` = not opened). MoonBit maps EAGAIN /
 * EOF to `ReceiveOutcome` values via the `mbt_avcodec_error_*`
 * helpers below (values come from the headers, never hardcoded).
 *
 * Cross-package C contracts (other packages' glue links these exact
 * symbols; do not rename):
 *  - `void *mbt_avcodec_packet_ptr(moonbit_value_t handle)` — borrowed
 *    raw `AVPacket*` for a Packet handle, or NULL when closed/null.
 *  - `moonbit_value_t mbt_avcodec_wrap_packet(void *pkt)` — takes
 *    ownership of an `av_packet_alloc`-class pointer; the finalizer
 *    frees it (`av_packet_free`). NULL in -> NULL out (callers must
 *    check `mbt_avcodec_packet_is_null` first if NULL is possible).
 *  - `void *mbt_avcodec_packet_new_raw(void)` — `av_packet_alloc()`
 *    unwrapped (possibly NULL). Ownership stays with the caller until
 *    `mbt_avcodec_wrap_packet`.
 *  - `int32_t mbt_avcodec_packet_is_null(void *pkt)` — 1 iff NULL.
 * AvUtil Frame contract consumed here (implemented in AvUtil/glue.c):
 *  - `void *mbt_avutil_frame_new_raw(void)`, `moonbit_value_t
 *    mbt_avutil_wrap_frame(void *)` (owns), `int32_t
 *    mbt_avutil_frame_is_null(void *)`. Declared extern in avcodec.mbt
 *    (MoonBit side) and used from MoonBit, not from this file.
 */

#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <libavcodec/avcodec.h>
#include <libavcodec/packet.h>
#include <libavutil/channel_layout.h>
#include <libavutil/error.h>
#include <moonbit.h>

typedef void *moonbit_value_t;

extern moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s);
extern char *mbt_ffmpeg_path_to_cstr(moonbit_bytes_t b, char *stack_buf,
                                     size_t stack_cap, int *heap_flag,
                                     int32_t *errnum);
extern void mbt_ffmpeg_free_cstr(char *p, int heap_flag);

/* ------------------------------------------------------------------ */
/* Day-one slice (kept verbatim): name copy + decoder existence probe  */
/* ------------------------------------------------------------------ */

moonbit_bytes_t mbt_avcodec_name_bytes(int32_t codec_id) {
  return mbt_ffmpeg_copy_cstring(avcodec_get_name((enum AVCodecID)codec_id));
}

int32_t mbt_avcodec_find_decoder_by_name(moonbit_bytes_t name) {
  char stack_buf[128];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *cname = mbt_ffmpeg_path_to_cstr(name, stack_buf, sizeof(stack_buf),
                                        &heap_flag, &errnum);
  if (cname == NULL) {
    return errnum;
  }
  const AVCodec *codec = avcodec_find_decoder_by_name(cname);
  mbt_ffmpeg_free_cstr(cname, heap_flag);
  return codec != NULL ? 1 : 0;
}

/* ------------------------------------------------------------------ */
/* Codec handle: borrowed const AVCodec*, NO-OP finalizer (never free) */
/* ------------------------------------------------------------------ */

typedef struct {
  const AVCodec *codec;
} mbt_codec_t;

static void mbt_codec_finalize(void *p) {
  /* Borrowed static codec descriptor: intentionally a no-op. Codecs
     are owned by libavcodec and must never be freed. */
  (void)p;
}

static moonbit_value_t mbt_wrap_codec(const AVCodec *codec) {
  mbt_codec_t *h = (mbt_codec_t *)moonbit_make_external_object(
      mbt_codec_finalize, sizeof(mbt_codec_t));
  h->codec = codec;
  return (moonbit_value_t)h;
}

static const AVCodec *mbt_unwrap_codec(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  return ((mbt_codec_t *)obj)->codec;
}

/* `avcodec_find_decoder(id)` wrapped, or NULL when unregistered. */
void *mbt_avcodec_find_decoder(int32_t codec_id) {
  const AVCodec *codec = avcodec_find_decoder((enum AVCodecID)codec_id);
  return codec == NULL ? NULL : mbt_wrap_codec(codec);
}

/* `avcodec_find_decoder_by_name(name)` wrapped, or NULL when not
 * found or when `name` cannot convert to a C string (interior NUL). */
void *mbt_avcodec_find_decoder_by_name_ptr(moonbit_bytes_t name) {
  char stack_buf[128];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *cname = mbt_ffmpeg_path_to_cstr(name, stack_buf, sizeof(stack_buf),
                                        &heap_flag, &errnum);
  if (cname == NULL) {
    return NULL;
  }
  const AVCodec *codec = avcodec_find_decoder_by_name(cname);
  mbt_ffmpeg_free_cstr(cname, heap_flag);
  return codec == NULL ? NULL : mbt_wrap_codec(codec);
}

int32_t mbt_avcodec_codec_is_null(void *p) { return p == NULL ? 1 : 0; }

moonbit_value_t mbt_avcodec_assume_codec(void *p) {
  return (moonbit_value_t)p;
}

/* Copied `codec->name` (empty when the handle is null). */
moonbit_bytes_t mbt_avcodec_codec_name(moonbit_value_t obj) {
  const AVCodec *codec = mbt_unwrap_codec(obj);
  return mbt_ffmpeg_copy_cstring(codec == NULL ? NULL : codec->name);
}

/* `codec->id` (AV_CODEC_ID_NONE == 0 when the handle is null). */
int32_t mbt_avcodec_codec_id(moonbit_value_t obj) {
  const AVCodec *codec = mbt_unwrap_codec(obj);
  return codec == NULL ? 0 : (int32_t)codec->id;
}

/* ------------------------------------------------------------------ */
/* CodecContext handle: owning AVCodecContext* + opened typestate flag*/
/* ------------------------------------------------------------------ */

typedef struct {
  AVCodecContext *ctx;
  int opened; /* 1 only after a successful avcodec_open2 */
} mbt_codec_context_t;

static void mbt_codec_context_finalize(void *p) {
  mbt_codec_context_t *h = (mbt_codec_context_t *)p;
  if (h != NULL && h->ctx != NULL) {
    avcodec_free_context(&h->ctx);
    h->ctx = NULL;
    h->opened = 0;
  }
}

static moonbit_value_t mbt_wrap_codec_context(AVCodecContext *ctx) {
  mbt_codec_context_t *h = (mbt_codec_context_t *)moonbit_make_external_object(
      mbt_codec_context_finalize, sizeof(mbt_codec_context_t));
  h->ctx = ctx;
  h->opened = 0;
  return (moonbit_value_t)h;
}

static mbt_codec_context_t *mbt_unwrap_context_handle(moonbit_value_t obj) {
  return obj == NULL ? NULL : (mbt_codec_context_t *)obj;
}

static AVCodecContext *mbt_unwrap_context(moonbit_value_t obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  return h == NULL ? NULL : h->ctx;
}

/* `avcodec_alloc_context3(codec)` wrapped (opened = 0), or NULL when
 * the codec handle is null or allocation fails. */
void *mbt_avcodec_alloc_context(moonbit_value_t codec_obj) {
  const AVCodec *codec = mbt_unwrap_codec(codec_obj);
  if (codec == NULL) {
    return NULL;
  }
  AVCodecContext *ctx = avcodec_alloc_context3(codec);
  return ctx == NULL ? NULL : mbt_wrap_codec_context(ctx);
}

int32_t mbt_avcodec_context_is_null(void *p) { return p == NULL ? 1 : 0; }

moonbit_value_t mbt_avcodec_assume_context(void *p) {
  return (moonbit_value_t)p;
}

/* `avcodec_open2(ctx, codec, NULL)`; sets the opened flag on success.
 * AVERROR(EINVAL) when the context is closed/null, already opened, or
 * the codec handle is null. */
int32_t mbt_avcodec_open_context(moonbit_value_t obj,
                                 moonbit_value_t codec_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  const AVCodec *codec = mbt_unwrap_codec(codec_obj);
  if (h == NULL || h->ctx == NULL || codec == NULL) {
    return AVERROR(EINVAL);
  }
  if (h->opened) {
    return AVERROR(EINVAL);
  }
  int ret = avcodec_open2(h->ctx, codec, NULL);
  if (ret >= 0) {
    h->opened = 1;
  }
  return ret;
}

/* Explicit close: idempotent; frees the context and clears `opened`.
 * The finalizer later sees NULL. A closed context is dead — allocate a
 * new one instead of reopening. */
void mbt_avcodec_close_context(moonbit_value_t obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (h != NULL && h->ctx != NULL) {
    avcodec_free_context(&h->ctx);
    h->ctx = NULL;
    h->opened = 0;
  }
}

int32_t mbt_avcodec_context_is_open(moonbit_value_t obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  return h != NULL && h->opened && h->ctx != NULL ? 1 : 0;
}

/* Before-open parameter setters for hand-built decoders that have no
 * AVStream/AVCodecParameters to copy from (the minimal item-5
 * substitute; the stream-parameter path stays with AvFormat).
 * AVERROR(EINVAL) when closed/null, already opened, or the value is
 * not positive. */
int32_t mbt_avcodec_context_set_sample_rate(moonbit_value_t obj,
                                            int32_t sample_rate) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (h == NULL || h->ctx == NULL || h->opened || sample_rate <= 0) {
    return AVERROR(EINVAL);
  }
  h->ctx->sample_rate = sample_rate;
  return 0;
}

int32_t mbt_avcodec_context_set_channels(moonbit_value_t obj,
                                         int32_t channels) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (h == NULL || h->ctx == NULL || h->opened || channels <= 0) {
    return AVERROR(EINVAL);
  }
  av_channel_layout_default(&h->ctx->ch_layout, channels);
  return 0;
}

/* `ctx->codec_id` (AV_CODEC_ID_NONE == 0 when closed/null). */
int32_t mbt_avcodec_context_codec_id(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : (int32_t)ctx->codec_id;
}

/* ------------------------------------------------------------------ */
/* Packet handle: owning AVPacket*                                     */
/* ------------------------------------------------------------------ */

typedef struct {
  AVPacket *pkt;
} mbt_packet_t;

static void mbt_packet_finalize(void *p) {
  mbt_packet_t *h = (mbt_packet_t *)p;
  if (h != NULL && h->pkt != NULL) {
    av_packet_free(&h->pkt);
    h->pkt = NULL;
  }
}

static moonbit_value_t mbt_wrap_packet(AVPacket *pkt) {
  if (pkt == NULL) {
    return NULL;
  }
  mbt_packet_t *h = (mbt_packet_t *)moonbit_make_external_object(
      mbt_packet_finalize, sizeof(mbt_packet_t));
  h->pkt = pkt;
  return (moonbit_value_t)h;
}

static AVPacket *mbt_unwrap_packet(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  return ((mbt_packet_t *)obj)->pkt;
}

/* --- Cross-package contract for the AvFormat agent (see header) --- */

void *mbt_avcodec_packet_ptr(moonbit_value_t handle) {
  return (void *)mbt_unwrap_packet(handle);
}

moonbit_value_t mbt_avcodec_wrap_packet(void *pkt) {
  return mbt_wrap_packet((AVPacket *)pkt);
}

void *mbt_avcodec_packet_new_raw(void) { return (void *)av_packet_alloc(); }

int32_t mbt_avcodec_packet_is_null(void *pkt) { return pkt == NULL ? 1 : 0; }

/* --- Packet accessors / lifecycle (MoonBit overlay) --- */

/* Payload copy: fresh Bytes holding `pkt->data[0..size)`; empty when
 * the handle is closed/null or the packet carries no data. */
moonbit_bytes_t mbt_avcodec_packet_data(moonbit_value_t obj) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  if (pkt == NULL || pkt->data == NULL || pkt->size <= 0) {
    return moonbit_make_bytes_raw(0);
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw(pkt->size);
  if (out != NULL) {
    memcpy(out, pkt->data, (size_t)pkt->size);
  }
  return out;
}

int32_t mbt_avcodec_packet_size(moonbit_value_t obj) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  return pkt == NULL ? 0 : pkt->size;
}

/* AV_NOPTS_VALUE (INT64_MIN) when unset/closed, per libav semantics. */
int64_t mbt_avcodec_packet_pts(moonbit_value_t obj) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  return pkt == NULL ? INT64_MIN : pkt->pts;
}

int64_t mbt_avcodec_packet_dts(moonbit_value_t obj) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  return pkt == NULL ? INT64_MIN : pkt->dts;
}

int32_t mbt_avcodec_packet_stream_index(moonbit_value_t obj) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  return pkt == NULL ? 0 : pkt->stream_index;
}

int32_t mbt_avcodec_packet_flags(moonbit_value_t obj) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  return pkt == NULL ? 0 : pkt->flags;
}

/* Replace the payload with a copy of borrowed `data`
 * (`av_packet_unref` + `av_new_packet` + memcpy). AVERROR(EINVAL)
 * when the handle is closed/null. */
int32_t mbt_avcodec_packet_set_data(moonbit_value_t obj,
                                    moonbit_bytes_t data) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  if (pkt == NULL) {
    return AVERROR(EINVAL);
  }
  size_t n = data == NULL ? 0 : (size_t)Moonbit_array_length(data);
  av_packet_unref(pkt);
  int ret = av_new_packet(pkt, (int)n);
  if (ret < 0) {
    return ret;
  }
  if (n > 0) {
    memcpy(pkt->data, data, n);
  }
  return 0;
}

/* `av_packet_unref`: payload released, allocation kept reusable. */
void mbt_avcodec_packet_unref(moonbit_value_t obj) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  if (pkt != NULL) {
    av_packet_unref(pkt);
  }
}

/* Explicit close: idempotent; frees the packet (`av_packet_free`). */
void mbt_avcodec_packet_close(moonbit_value_t obj) {
  mbt_packet_t *h = obj == NULL ? NULL : (mbt_packet_t *)obj;
  if (h != NULL && h->pkt != NULL) {
    av_packet_free(&h->pkt);
    h->pkt = NULL;
  }
}

/* ------------------------------------------------------------------ */
/* Decode send/receive                                                 */
/* ------------------------------------------------------------------ */

/* `avcodec_send_packet(ctx, pkt)`; AVERROR(EINVAL) before open or on
 * a closed/null packet handle. */
int32_t mbt_avcodec_send_packet(moonbit_value_t ctx_obj,
                                moonbit_value_t pkt_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(ctx_obj);
  AVPacket *pkt = mbt_unwrap_packet(pkt_obj);
  if (h == NULL || h->ctx == NULL || !h->opened || pkt == NULL) {
    return AVERROR(EINVAL);
  }
  return avcodec_send_packet(h->ctx, pkt);
}

/* `avcodec_send_packet(ctx, NULL)` — flush/EOF signal; AVERROR(EINVAL)
 * before open. */
int32_t mbt_avcodec_send_packet_flush(moonbit_value_t ctx_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(ctx_obj);
  if (h == NULL || h->ctx == NULL || !h->opened) {
    return AVERROR(EINVAL);
  }
  return avcodec_send_packet(h->ctx, NULL);
}

/* `avcodec_receive_frame(ctx, raw_frame)` into a caller-allocated raw
 * frame (from `mbt_avutil_frame_new_raw`); does NOT take ownership of
 * `raw_frame` on any path. AVERROR(EINVAL) before open or on a NULL
 * raw frame. */
int32_t mbt_avcodec_receive_frame(moonbit_value_t ctx_obj, void *raw_frame) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(ctx_obj);
  if (h == NULL || h->ctx == NULL || !h->opened || raw_frame == NULL) {
    return AVERROR(EINVAL);
  }
  return avcodec_receive_frame(h->ctx, (AVFrame *)raw_frame);
}

/* libav error codes used by the MoonBit-side outcome mapping, taken
 * from the headers (never hardcoded magic numbers in MoonBit). */
int32_t mbt_avcodec_error_eagain(void) { return AVERROR(EAGAIN); }

int32_t mbt_avcodec_error_eof(void) { return AVERROR_EOF; }
