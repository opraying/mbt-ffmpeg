/*
 * AvCodec glue — decode + encode milestone (libavcodec).
 *
 * Handles follow the AvFormat/glue.c pattern exactly: the MoonBit value
 * is a `moonbit_make_external_object` payload holding the raw pointer,
 * with a Class-A finalizer (direct, non-blocking, no MoonBit upcall),
 * an explicit idempotent close entry point that nulls the slot, and
 * nullable C results adopted in MoonBit (`None` iff NULL). Struct
 * fields are read here in C, never via a MoonBit-side struct layout.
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
 *  - `AVCodecParameters*` is OWNED (`avcodec_parameters_alloc` /
 *    `avcodec_parameters_free` in the finalizer).
 *
 * Error channel for receive: `mbt_avcodec_receive_frame` /
 * `mbt_avcodec_receive_packet` return the raw libav return code
 * directly (`>= 0` success, `AVERROR(EAGAIN)` = would-block,
 * `AVERROR_EOF` = drained after flush, other `< 0` = real error,
 * `AVERROR(EINVAL)` = not opened). MoonBit maps EAGAIN / EOF to
 * outcome values via the `mbt_avcodec_error_*` helpers below.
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
 *  - `void *mbt_avcodec_parameters_ptr(moonbit_value_t handle)` —
 *    borrowed raw `AVCodecParameters*`, or NULL when closed/null.
 *  - `moonbit_value_t mbt_avcodec_wrap_parameters(void *par)` — takes
 *    ownership of an `avcodec_parameters_alloc`-class pointer.
 *  - `void *mbt_avcodec_parameters_new_raw(void)` — alloc unwrapped.
 *  - `int32_t mbt_avcodec_parameters_is_null(void *par)` — 1 iff NULL.
 * AvUtil Frame contract consumed here (implemented in AvUtil/glue.c):
 *  - `void *mbt_avutil_frame_ptr(moonbit_value_t)`, `void *`
 *    `mbt_avutil_frame_new_raw(void)`, `moonbit_value_t
 *    mbt_avutil_wrap_frame(void *)`, `int32_t
 *    mbt_avutil_frame_is_null(void *)`.
 *
 * AvUtil Dictionary handle layout is `{ AVDictionary *dict }` (see
 * AvUtil/glue.c); `open_with_options` unwraps that slot in place so
 * `avcodec_open2` can consume recognized keys.
 */

#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <libavcodec/avcodec.h>
#include <libavcodec/bsf.h>
#include <libavcodec/packet.h>
#include <libavutil/channel_layout.h>
#include <libavutil/buffer.h>
#include <libavutil/dict.h>
#include <libavutil/error.h>
#include <libavutil/frame.h>
#include <libavutil/mem.h>
#include <libavutil/rational.h>
#include <moonbit.h>

typedef void *moonbit_value_t;

extern moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s);
extern char *mbt_ffmpeg_path_to_cstr(moonbit_bytes_t b, char *stack_buf,
                                     size_t stack_cap, int *heap_flag,
                                     int32_t *errnum);
extern void mbt_ffmpeg_free_cstr(char *p, int heap_flag);
extern const void *mbt_ffmpeg_bytes_ptr(moonbit_bytes_t b);
extern size_t mbt_ffmpeg_bytes_len(moonbit_bytes_t b);

/* AvUtil cross-package frame contract (AvUtil/glue.c). */
extern void *mbt_avutil_frame_ptr(moonbit_value_t handle);
extern void *mbt_avutil_frame_new_raw(void);
extern void *mbt_avutil_hwdevice_ref(moonbit_value_t handle);
extern void *mbt_avutil_hwframes_ref(moonbit_value_t handle);
extern moonbit_value_t mbt_avutil_wrap_hwframes(void *raw_ref);

/* AvUtil Dictionary handle layout (AvUtil/glue.c). */
typedef struct {
  AVDictionary *dict;
} mbt_avutil_dict_t;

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

int32_t mbt_avcodec_find_encoder_by_name(moonbit_bytes_t name) {
  char stack_buf[128];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *cname = mbt_ffmpeg_path_to_cstr(name, stack_buf, sizeof(stack_buf),
                                        &heap_flag, &errnum);
  if (cname == NULL) {
    return errnum;
  }
  const AVCodec *codec = avcodec_find_encoder_by_name(cname);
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

/* `avcodec_find_encoder(id)` wrapped, or NULL when unregistered. */
void *mbt_avcodec_find_encoder(int32_t codec_id) {
  const AVCodec *codec = avcodec_find_encoder((enum AVCodecID)codec_id);
  return codec == NULL ? NULL : mbt_wrap_codec(codec);
}

static void *mbt_avcodec_find_by_name(moonbit_bytes_t name, int encoder) {
  char stack_buf[128];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *cname = mbt_ffmpeg_path_to_cstr(name, stack_buf, sizeof(stack_buf),
                                        &heap_flag, &errnum);
  if (cname == NULL) {
    return NULL;
  }
  const AVCodec *codec = encoder ? avcodec_find_encoder_by_name(cname)
                                 : avcodec_find_decoder_by_name(cname);
  mbt_ffmpeg_free_cstr(cname, heap_flag);
  return codec == NULL ? NULL : mbt_wrap_codec(codec);
}

/* `avcodec_find_decoder_by_name(name)` wrapped, or NULL when not
 * found or when `name` cannot convert to a C string (interior NUL). */
void *mbt_avcodec_find_decoder_by_name_ptr(moonbit_bytes_t name) {
  return mbt_avcodec_find_by_name(name, 0);
}

void *mbt_avcodec_find_encoder_by_name_ptr(moonbit_bytes_t name) {
  return mbt_avcodec_find_by_name(name, 1);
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

int32_t mbt_avcodec_codec_type(moonbit_value_t obj) {
  const AVCodec *codec = mbt_unwrap_codec(obj);
  return codec == NULL ? (int32_t)AVMEDIA_TYPE_UNKNOWN : (int32_t)codec->type;
}

/* ------------------------------------------------------------------ */
/* CodecContext handle: owning AVCodecContext* + opened typestate flag*/
/* ------------------------------------------------------------------ */

typedef struct {
  AVCodecContext *ctx;
  int opened; /* 1 only after a successful avcodec_open2 */
  AVFrame *scratch_frame;
  AVPacket *scratch_pkt;
  int32_t last_receive_rc;
} mbt_codec_context_t;

static void mbt_codec_context_finalize(void *p) {
  mbt_codec_context_t *h = (mbt_codec_context_t *)p;
  if (h != NULL) {
    if (h->scratch_frame != NULL) {
      av_frame_free(&h->scratch_frame);
      h->scratch_frame = NULL;
    }
    if (h->scratch_pkt != NULL) {
      av_packet_free(&h->scratch_pkt);
      h->scratch_pkt = NULL;
    }
    if (h->ctx != NULL) {
      avcodec_free_context(&h->ctx);
      h->ctx = NULL;
      h->opened = 0;
    }
  }
}

static moonbit_value_t mbt_wrap_codec_context(AVCodecContext *ctx) {
  mbt_codec_context_t *h = (mbt_codec_context_t *)moonbit_make_external_object(
      mbt_codec_context_finalize, sizeof(mbt_codec_context_t));
  h->ctx = ctx;
  h->opened = 0;
  h->scratch_frame = NULL;
  h->scratch_pkt = NULL;
  h->last_receive_rc = 0;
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

int32_t mbt_avcodec_context_is_null(void *p) { return p == NULL ? 1 : 0; }

moonbit_value_t mbt_avcodec_assume_context(void *p) {
  return (moonbit_value_t)p;
}

/* `avcodec_open2(ctx, codec, opts)`; sets the opened flag on success.
 * AVERROR(EINVAL) when the context is closed/null, already opened, or
 * the codec handle is null. `dict_obj` may be NULL (no options). */
int32_t mbt_avcodec_open_context_opts(moonbit_value_t obj,
                                      moonbit_value_t codec_obj,
                                      moonbit_value_t dict_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  const AVCodec *codec = mbt_unwrap_codec(codec_obj);
  if (h == NULL || h->ctx == NULL || codec == NULL) {
    return AVERROR(EINVAL);
  }
  if (h->opened) {
    return AVERROR(EINVAL);
  }
  AVDictionary **opts = NULL;
  if (dict_obj != NULL) {
    opts = &((mbt_avutil_dict_t *)dict_obj)->dict;
  }
  mbt_ensure_subtitle_header(h->ctx, codec);
  int ret = avcodec_open2(h->ctx, codec, opts);
  if (ret >= 0) {
    h->opened = 1;
  }
  return ret;
}

int32_t mbt_avcodec_open_context(moonbit_value_t obj,
                                 moonbit_value_t codec_obj) {
  return mbt_avcodec_open_context_opts(obj, codec_obj, NULL);
}

/* Explicit close: idempotent; frees the context and clears `opened`.
 * The finalizer later sees NULL. A closed context is dead — allocate a
 * new one instead of reopening. */
void mbt_avcodec_close_context(moonbit_value_t obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (h != NULL) {
    if (h->scratch_frame != NULL) {
      av_frame_free(&h->scratch_frame);
      h->scratch_frame = NULL;
    }
    if (h->scratch_pkt != NULL) {
      av_packet_free(&h->scratch_pkt);
      h->scratch_pkt = NULL;
    }
    if (h->ctx != NULL) {
      avcodec_free_context(&h->ctx);
      h->ctx = NULL;
      h->opened = 0;
    }
  }
}

int32_t mbt_avcodec_context_is_open(moonbit_value_t obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  return h != NULL && h->opened && h->ctx != NULL ? 1 : 0;
}

int32_t mbt_avcodec_context_is_closed(moonbit_value_t obj) {
  return mbt_unwrap_context(obj) == NULL ? 1 : 0;
}

/* Before-open parameter setters. AVERROR(EINVAL) when closed/null,
 * already opened, or the value is invalid. */
static int mbt_ctx_writable(mbt_codec_context_t *h) {
  return h != NULL && h->ctx != NULL && !h->opened;
}

int32_t mbt_avcodec_context_set_sample_rate(moonbit_value_t obj,
                                            int32_t sample_rate) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h) || sample_rate <= 0) {
    return AVERROR(EINVAL);
  }
  h->ctx->sample_rate = sample_rate;
  return 0;
}

int32_t mbt_avcodec_context_set_channels(moonbit_value_t obj,
                                         int32_t channels) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h) || channels <= 0) {
    return AVERROR(EINVAL);
  }
  av_channel_layout_uninit(&h->ctx->ch_layout);
  av_channel_layout_default(&h->ctx->ch_layout, channels);
  return 0;
}

int32_t mbt_avcodec_context_set_channel_layout(moonbit_value_t obj,
                                               uint64_t mask) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h) || mask == 0) {
    return AVERROR(EINVAL);
  }
  av_channel_layout_uninit(&h->ctx->ch_layout);
  return av_channel_layout_from_mask(&h->ctx->ch_layout, mask);
}

int32_t mbt_avcodec_context_set_width(moonbit_value_t obj, int32_t v) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h) || v <= 0) {
    return AVERROR(EINVAL);
  }
  h->ctx->width = v;
  return 0;
}

int32_t mbt_avcodec_context_set_height(moonbit_value_t obj, int32_t v) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h) || v <= 0) {
    return AVERROR(EINVAL);
  }
  h->ctx->height = v;
  return 0;
}

int32_t mbt_avcodec_context_set_pix_fmt(moonbit_value_t obj, int32_t v) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h)) {
    return AVERROR(EINVAL);
  }
  h->ctx->pix_fmt = (enum AVPixelFormat)v;
  return 0;
}

int32_t mbt_avcodec_context_set_sample_fmt(moonbit_value_t obj, int32_t v) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h)) {
    return AVERROR(EINVAL);
  }
  h->ctx->sample_fmt = (enum AVSampleFormat)v;
  return 0;
}

int32_t mbt_avcodec_context_set_bit_rate(moonbit_value_t obj, int64_t v) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h) || v < 0) {
    return AVERROR(EINVAL);
  }
  h->ctx->bit_rate = v;
  return 0;
}

int32_t mbt_avcodec_context_set_gop_size(moonbit_value_t obj, int32_t v) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h) || v < 0) {
    return AVERROR(EINVAL);
  }
  h->ctx->gop_size = v;
  return 0;
}

int32_t mbt_avcodec_context_set_max_b_frames(moonbit_value_t obj, int32_t v) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h) || v < 0) {
    return AVERROR(EINVAL);
  }
  h->ctx->max_b_frames = v;
  return 0;
}

int32_t mbt_avcodec_context_set_time_base(moonbit_value_t obj, int64_t num,
                                          int64_t den) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h) || den == 0) {
    return AVERROR(EINVAL);
  }
  h->ctx->time_base = (AVRational){(int)num, (int)den};
  return 0;
}

/* `ctx->codec_id` (AV_CODEC_ID_NONE == 0 when closed/null). */
int32_t mbt_avcodec_context_codec_id(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : (int32_t)ctx->codec_id;
}

int32_t mbt_avcodec_context_codec_type(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? (int32_t)AVMEDIA_TYPE_UNKNOWN : (int32_t)ctx->codec_type;
}

int32_t mbt_avcodec_context_sample_rate(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : ctx->sample_rate;
}

int32_t mbt_avcodec_context_channels(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : ctx->ch_layout.nb_channels;
}

uint64_t mbt_avcodec_context_channel_layout(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  if (ctx == NULL) {
    return 0;
  }
  if (ctx->ch_layout.order == AV_CHANNEL_ORDER_NATIVE) {
    return ctx->ch_layout.u.mask;
  }
  return 0;
}

int32_t mbt_avcodec_context_width(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : ctx->width;
}

int32_t mbt_avcodec_context_height(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : ctx->height;
}

int32_t mbt_avcodec_context_pix_fmt(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? (int32_t)AV_PIX_FMT_NONE : (int32_t)ctx->pix_fmt;
}

int32_t mbt_avcodec_context_sample_fmt(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? (int32_t)AV_SAMPLE_FMT_NONE : (int32_t)ctx->sample_fmt;
}

int64_t mbt_avcodec_context_bit_rate(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : ctx->bit_rate;
}

int32_t mbt_avcodec_context_gop_size(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : ctx->gop_size;
}

int32_t mbt_avcodec_context_max_b_frames(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : ctx->max_b_frames;
}

int64_t mbt_avcodec_context_time_base_num(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : (int64_t)ctx->time_base.num;
}

int64_t mbt_avcodec_context_time_base_den(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : (int64_t)ctx->time_base.den;
}

int32_t mbt_avcodec_flush_buffers(moonbit_value_t obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (h == NULL || h->ctx == NULL || !h->opened) {
    return AVERROR(EINVAL);
  }
  avcodec_flush_buffers(h->ctx);
  return 0;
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

int64_t mbt_avcodec_packet_duration(moonbit_value_t obj) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  return pkt == NULL ? 0 : pkt->duration;
}

int32_t mbt_avcodec_packet_stream_index(moonbit_value_t obj) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  return pkt == NULL ? 0 : pkt->stream_index;
}

int32_t mbt_avcodec_packet_flags(moonbit_value_t obj) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  return pkt == NULL ? 0 : pkt->flags;
}

int32_t mbt_avcodec_packet_set_pts(moonbit_value_t obj, int64_t v) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  if (pkt == NULL) {
    return AVERROR(EINVAL);
  }
  pkt->pts = v;
  return 0;
}

int32_t mbt_avcodec_packet_set_dts(moonbit_value_t obj, int64_t v) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  if (pkt == NULL) {
    return AVERROR(EINVAL);
  }
  pkt->dts = v;
  return 0;
}

int32_t mbt_avcodec_packet_set_duration(moonbit_value_t obj, int64_t v) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  if (pkt == NULL) {
    return AVERROR(EINVAL);
  }
  pkt->duration = v;
  return 0;
}

int32_t mbt_avcodec_packet_set_stream_index(moonbit_value_t obj, int32_t v) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  if (pkt == NULL) {
    return AVERROR(EINVAL);
  }
  pkt->stream_index = v;
  return 0;
}

int32_t mbt_avcodec_packet_set_flags(moonbit_value_t obj, int32_t v) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  if (pkt == NULL) {
    return AVERROR(EINVAL);
  }
  pkt->flags = v;
  return 0;
}

int32_t mbt_avcodec_packet_rescale_ts(moonbit_value_t obj, int64_t src_num,
                                      int64_t src_den, int64_t dst_num,
                                      int64_t dst_den) {
  AVPacket *pkt = mbt_unwrap_packet(obj);
  if (pkt == NULL || src_den == 0 || dst_den == 0) {
    return AVERROR(EINVAL);
  }
  av_packet_rescale_ts(pkt, (AVRational){(int)src_num, (int)src_den},
                       (AVRational){(int)dst_num, (int)dst_den});
  return 0;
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
/* CodecParameters handle: owning AVCodecParameters*                   */
/* ------------------------------------------------------------------ */

typedef struct {
  AVCodecParameters *par;
} mbt_codec_parameters_t;

static void mbt_codec_parameters_finalize(void *p) {
  mbt_codec_parameters_t *h = (mbt_codec_parameters_t *)p;
  if (h != NULL && h->par != NULL) {
    avcodec_parameters_free(&h->par);
    h->par = NULL;
  }
}

static moonbit_value_t mbt_wrap_parameters(AVCodecParameters *par) {
  if (par == NULL) {
    return NULL;
  }
  mbt_codec_parameters_t *h = (mbt_codec_parameters_t *)moonbit_make_external_object(
      mbt_codec_parameters_finalize, sizeof(mbt_codec_parameters_t));
  h->par = par;
  return (moonbit_value_t)h;
}

static AVCodecParameters *mbt_unwrap_parameters(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  return ((mbt_codec_parameters_t *)obj)->par;
}

void *mbt_avcodec_parameters_ptr(moonbit_value_t handle) {
  return (void *)mbt_unwrap_parameters(handle);
}

moonbit_value_t mbt_avcodec_wrap_parameters(void *par) {
  return mbt_wrap_parameters((AVCodecParameters *)par);
}

void *mbt_avcodec_parameters_new_raw(void) {
  return (void *)avcodec_parameters_alloc();
}

int32_t mbt_avcodec_parameters_is_null(void *par) {
  return par == NULL ? 1 : 0;
}

moonbit_value_t mbt_avcodec_assume_parameters(void *p) {
  return (moonbit_value_t)p;
}

void *mbt_avcodec_parameters_alloc(void) {
  AVCodecParameters *par = avcodec_parameters_alloc();
  return par == NULL ? NULL : mbt_wrap_parameters(par);
}

void mbt_avcodec_parameters_close(moonbit_value_t obj) {
  mbt_codec_parameters_t *h = obj == NULL ? NULL : (mbt_codec_parameters_t *)obj;
  if (h != NULL && h->par != NULL) {
    avcodec_parameters_free(&h->par);
    h->par = NULL;
  }
}

int32_t mbt_avcodec_parameters_codec_type(moonbit_value_t obj) {
  AVCodecParameters *par = mbt_unwrap_parameters(obj);
  return par == NULL ? (int32_t)AVMEDIA_TYPE_UNKNOWN : (int32_t)par->codec_type;
}

int32_t mbt_avcodec_parameters_codec_id(moonbit_value_t obj) {
  AVCodecParameters *par = mbt_unwrap_parameters(obj);
  return par == NULL ? 0 : (int32_t)par->codec_id;
}

int32_t mbt_avcodec_parameters_width(moonbit_value_t obj) {
  AVCodecParameters *par = mbt_unwrap_parameters(obj);
  return par == NULL ? 0 : par->width;
}

int32_t mbt_avcodec_parameters_height(moonbit_value_t obj) {
  AVCodecParameters *par = mbt_unwrap_parameters(obj);
  return par == NULL ? 0 : par->height;
}

int32_t mbt_avcodec_parameters_format(moonbit_value_t obj) {
  AVCodecParameters *par = mbt_unwrap_parameters(obj);
  return par == NULL ? -1 : par->format;
}

int32_t mbt_avcodec_parameters_sample_rate(moonbit_value_t obj) {
  AVCodecParameters *par = mbt_unwrap_parameters(obj);
  return par == NULL ? 0 : par->sample_rate;
}

int32_t mbt_avcodec_parameters_channels(moonbit_value_t obj) {
  AVCodecParameters *par = mbt_unwrap_parameters(obj);
  return par == NULL ? 0 : par->ch_layout.nb_channels;
}

int64_t mbt_avcodec_parameters_bit_rate(moonbit_value_t obj) {
  AVCodecParameters *par = mbt_unwrap_parameters(obj);
  return par == NULL ? 0 : par->bit_rate;
}

moonbit_bytes_t mbt_avcodec_parameters_extradata(moonbit_value_t obj) {
  AVCodecParameters *par = mbt_unwrap_parameters(obj);
  if (par == NULL || par->extradata == NULL || par->extradata_size <= 0) {
    return moonbit_make_bytes_raw(0);
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw(par->extradata_size);
  if (out != NULL) {
    memcpy(out, par->extradata, (size_t)par->extradata_size);
  }
  return out;
}

int32_t mbt_avcodec_parameters_to_context(moonbit_value_t ctx_obj,
                                          moonbit_value_t par_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(ctx_obj);
  AVCodecParameters *par = mbt_unwrap_parameters(par_obj);
  if (h == NULL || h->ctx == NULL || h->opened || par == NULL) {
    return AVERROR(EINVAL);
  }
  return avcodec_parameters_to_context(h->ctx, par);
}

int32_t mbt_avcodec_parameters_from_context(moonbit_value_t par_obj,
                                            moonbit_value_t ctx_obj) {
  AVCodecParameters *par = mbt_unwrap_parameters(par_obj);
  AVCodecContext *ctx = mbt_unwrap_context(ctx_obj);
  if (par == NULL || ctx == NULL) {
    return AVERROR(EINVAL);
  }
  return avcodec_parameters_from_context(par, ctx);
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

void *mbt_avcodec_receive_frame_raw(moonbit_value_t ctx_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(ctx_obj);
  if (h == NULL || h->ctx == NULL || !h->opened) {
    if (h != NULL) {
      h->last_receive_rc = AVERROR(EINVAL);
    }
    return NULL;
  }
  if (h->scratch_frame == NULL) {
    h->scratch_frame = av_frame_alloc();
    if (h->scratch_frame == NULL) {
      h->last_receive_rc = AVERROR(ENOMEM);
      return NULL;
    }
  }
  int ret = avcodec_receive_frame(h->ctx, h->scratch_frame);
  h->last_receive_rc = (int32_t)ret;
  if (ret < 0) {
    return NULL;
  }
  AVFrame *out = h->scratch_frame;
  h->scratch_frame = NULL;
  return (void *)out;
}

int32_t mbt_avcodec_last_receive_rc(moonbit_value_t ctx_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(ctx_obj);
  return h != NULL ? h->last_receive_rc : AVERROR(EINVAL);
}

/* ------------------------------------------------------------------ */
/* Encode send/receive                                                 */
/* ------------------------------------------------------------------ */

int32_t mbt_avcodec_send_frame(moonbit_value_t ctx_obj,
                               moonbit_value_t frame_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(ctx_obj);
  AVFrame *frame =
      frame_obj != NULL ? (AVFrame *)mbt_avutil_frame_ptr(frame_obj) : NULL;
  if (h == NULL || h->ctx == NULL || !h->opened || frame == NULL) {
    return AVERROR(EINVAL);
  }
  if (h->ctx->codec_type == AVMEDIA_TYPE_AUDIO) {
    if (frame->ch_layout.nb_channels == 0 &&
        h->ctx->ch_layout.nb_channels > 0) {
      int ret = av_channel_layout_copy(&frame->ch_layout, &h->ctx->ch_layout);
      if (ret < 0) {
        return ret;
      }
    }
    if (frame->sample_rate == 0) {
      frame->sample_rate = h->ctx->sample_rate;
    }
    if (frame->format < 0) {
      frame->format = h->ctx->sample_fmt;
    }
  } else if (h->ctx->codec_type == AVMEDIA_TYPE_VIDEO) {
    if (frame->width == 0) {
      frame->width = h->ctx->width;
    }
    if (frame->height == 0) {
      frame->height = h->ctx->height;
    }
    if (frame->format < 0) {
      frame->format = h->ctx->pix_fmt;
    }
  }
  return avcodec_send_frame(h->ctx, frame);
}

int32_t mbt_avcodec_send_frame_flush(moonbit_value_t ctx_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(ctx_obj);
  if (h == NULL || h->ctx == NULL || !h->opened) {
    return AVERROR(EINVAL);
  }
  return avcodec_send_frame(h->ctx, NULL);
}

int32_t mbt_avcodec_receive_packet(moonbit_value_t ctx_obj,
                                   moonbit_value_t pkt_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(ctx_obj);
  AVPacket *pkt = mbt_unwrap_packet(pkt_obj);
  if (h == NULL || h->ctx == NULL || !h->opened || pkt == NULL) {
    return AVERROR(EINVAL);
  }
  return avcodec_receive_packet(h->ctx, pkt);
}

void *mbt_avcodec_receive_packet_raw(moonbit_value_t ctx_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(ctx_obj);
  if (h == NULL || h->ctx == NULL || !h->opened) {
    if (h != NULL) {
      h->last_receive_rc = AVERROR(EINVAL);
    }
    return NULL;
  }
  if (h->scratch_pkt == NULL) {
    h->scratch_pkt = av_packet_alloc();
    if (h->scratch_pkt == NULL) {
      h->last_receive_rc = AVERROR(ENOMEM);
      return NULL;
    }
  }
  int ret = avcodec_receive_packet(h->ctx, h->scratch_pkt);
  h->last_receive_rc = (int32_t)ret;
  if (ret < 0) {
    return NULL;
  }
  AVPacket *out = h->scratch_pkt;
  h->scratch_pkt = NULL;
  return (void *)out;
}

int32_t mbt_avcodec_raw_packet_is_null(void *raw) {
  return raw == NULL ? 1 : 0;
}

/* Copy codec-context video/audio params onto a caller-owned AvUtil
 * Frame and allocate buffers (`av_frame_get_buffer`). For audio,
 * `nb_samples` must be > 0 (or already set on the frame). */
int32_t mbt_avcodec_prepare_frame(moonbit_value_t ctx_obj,
                                  moonbit_value_t frame_obj,
                                  int32_t nb_samples) {
  AVCodecContext *ctx = mbt_unwrap_context(ctx_obj);
  AVFrame *f =
      frame_obj != NULL ? (AVFrame *)mbt_avutil_frame_ptr(frame_obj) : NULL;
  if (ctx == NULL || f == NULL) {
    return AVERROR(EINVAL);
  }
  if (f->buf[0] != NULL) {
    av_frame_unref(f);
  }
  if (ctx->codec_type == AVMEDIA_TYPE_AUDIO) {
    f->format = ctx->sample_fmt;
    f->sample_rate = ctx->sample_rate;
    av_channel_layout_uninit(&f->ch_layout);
    int ret = av_channel_layout_copy(&f->ch_layout, &ctx->ch_layout);
    if (ret < 0) {
      return ret;
    }
    if (nb_samples > 0) {
      f->nb_samples = nb_samples;
    }
    if (f->nb_samples <= 0) {
      return AVERROR(EINVAL);
    }
  } else {
    f->format = ctx->pix_fmt;
    f->width = ctx->width;
    f->height = ctx->height;
    if (f->width <= 0 || f->height <= 0) {
      return AVERROR(EINVAL);
    }
  }
  return av_frame_get_buffer(f, 0);
}

int32_t mbt_avcodec_frame_set_pts(moonbit_value_t frame_obj, int64_t pts) {
  AVFrame *f =
      frame_obj != NULL ? (AVFrame *)mbt_avutil_frame_ptr(frame_obj) : NULL;
  if (f == NULL) {
    return AVERROR(EINVAL);
  }
  f->pts = pts;
  return 0;
}

int64_t mbt_avcodec_frame_pts(moonbit_value_t frame_obj) {
  AVFrame *f =
      frame_obj != NULL ? (AVFrame *)mbt_avutil_frame_ptr(frame_obj) : NULL;
  return f == NULL ? INT64_MIN : f->pts;
}

/* libav error codes used by the MoonBit-side outcome mapping, taken
 * from the headers (never hardcoded magic numbers in MoonBit). */
int32_t mbt_avcodec_error_eagain(void) { return AVERROR(EAGAIN); }

int32_t mbt_avcodec_error_eof(void) { return AVERROR_EOF; }

/* ------------------------------------------------------------------ */
/* BitstreamFilter handle: owning AVBSFContext*                        */
/* ------------------------------------------------------------------ */

typedef struct {
  AVBSFContext *ctx;
} mbt_bsf_t;

static void mbt_bsf_finalize(void *p) {
  mbt_bsf_t *h = (mbt_bsf_t *)p;
  if (h != NULL && h->ctx != NULL) {
    av_bsf_free(&h->ctx);
    h->ctx = NULL;
  }
}

static moonbit_value_t mbt_wrap_bsf(AVBSFContext *ctx) {
  mbt_bsf_t *h = (mbt_bsf_t *)moonbit_make_external_object(mbt_bsf_finalize,
                                                          sizeof(mbt_bsf_t));
  h->ctx = ctx;
  return (moonbit_value_t)h;
}

static AVBSFContext *mbt_unwrap_bsf(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  return ((mbt_bsf_t *)obj)->ctx;
}

int32_t mbt_avcodec_bsf_exists(moonbit_bytes_t name) {
  char stack_buf[128];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *n = mbt_ffmpeg_path_to_cstr(name, stack_buf, sizeof(stack_buf),
                                    &heap_flag, &errnum);
  int32_t found;
  if (n == NULL) {
    return 0;
  }
  found = av_bsf_get_by_name(n) != NULL ? 1 : 0;
  mbt_ffmpeg_free_cstr(n, heap_flag);
  return found;
}

void *mbt_avcodec_bsf_alloc(moonbit_bytes_t name, void *errbuf) {
  char stack_buf[128];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *n;
  const AVBitStreamFilter *filter;
  AVBSFContext *ctx = NULL;
  int rc;
  if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
    ((int32_t *)errbuf)[0] = 0;
  }
  n = mbt_ffmpeg_path_to_cstr(name, stack_buf, sizeof(stack_buf), &heap_flag,
                              &errnum);
  if (n == NULL) {
    if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
      ((int32_t *)errbuf)[0] = errnum == 0 ? AVERROR(EINVAL) : errnum;
    }
    return NULL;
  }
  filter = av_bsf_get_by_name(n);
  mbt_ffmpeg_free_cstr(n, heap_flag);
  if (filter == NULL) {
    if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
      ((int32_t *)errbuf)[0] = AVERROR_BSF_NOT_FOUND;
    }
    return NULL;
  }
  rc = av_bsf_alloc(filter, &ctx);
  if (rc < 0 || ctx == NULL) {
    if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
      ((int32_t *)errbuf)[0] = rc < 0 ? rc : AVERROR(ENOMEM);
    }
    return NULL;
  }
  return mbt_wrap_bsf(ctx);
}

int32_t mbt_ffmpeg_bsf_is_null(void *p) { return p == NULL ? 1 : 0; }

moonbit_value_t mbt_ffmpeg_assume_bsf(void *p) { return (moonbit_value_t)p; }

int32_t mbt_avcodec_bsf_set_input_parameters(moonbit_value_t obj,
                                             moonbit_value_t par_obj) {
  AVBSFContext *ctx = mbt_unwrap_bsf(obj);
  AVCodecParameters *par = mbt_unwrap_parameters(par_obj);
  if (ctx == NULL || ctx->par_in == NULL || par == NULL) {
    return AVERROR(EINVAL);
  }
  return avcodec_parameters_copy(ctx->par_in, par);
}

int32_t mbt_avcodec_bsf_init(moonbit_value_t obj) {
  AVBSFContext *ctx = mbt_unwrap_bsf(obj);
  if (ctx == NULL) {
    return AVERROR(EINVAL);
  }
  return av_bsf_init(ctx);
}

int32_t mbt_avcodec_bsf_send_packet(moonbit_value_t obj, moonbit_value_t pkt_obj) {
  AVBSFContext *ctx = mbt_unwrap_bsf(obj);
  AVPacket *pkt;
  AVPacket *dup;
  int rc;
  if (ctx == NULL) {
    return AVERROR(EINVAL);
  }
  if (pkt_obj == NULL) {
    return av_bsf_send_packet(ctx, NULL);
  }
  pkt = mbt_unwrap_packet(pkt_obj);
  if (pkt == NULL) {
    return AVERROR(EINVAL);
  }
  dup = av_packet_clone(pkt);
  if (dup == NULL) {
    return AVERROR(ENOMEM);
  }
  rc = av_bsf_send_packet(ctx, dup);
  av_packet_free(&dup);
  return rc;
}

int32_t mbt_avcodec_bsf_send_flush(moonbit_value_t obj) {
  AVBSFContext *ctx = mbt_unwrap_bsf(obj);
  if (ctx == NULL) {
    return AVERROR(EINVAL);
  }
  return av_bsf_send_packet(ctx, NULL);
}

int32_t mbt_avcodec_bsf_receive_packet(moonbit_value_t obj,
                                       moonbit_value_t pkt_obj) {
  AVBSFContext *ctx = mbt_unwrap_bsf(obj);
  AVPacket *pkt = mbt_unwrap_packet(pkt_obj);
  if (ctx == NULL || pkt == NULL) {
    return AVERROR(EINVAL);
  }
  return av_bsf_receive_packet(ctx, pkt);
}

int32_t mbt_avcodec_bsf_flush(moonbit_value_t obj) {
  AVBSFContext *ctx = mbt_unwrap_bsf(obj);
  if (ctx == NULL) {
    return AVERROR(EINVAL);
  }
  av_bsf_flush(ctx);
  return 0;
}

void mbt_avcodec_bsf_close(moonbit_value_t obj) {
  mbt_bsf_t *h = (mbt_bsf_t *)obj;
  if (h != NULL && h->ctx != NULL) {
    av_bsf_free(&h->ctx);
    h->ctx = NULL;
  }
}

/* ------------------------------------------------------------------ */
/* CodecContext threading & hardware acceleration contexts             */
/* ------------------------------------------------------------------ */

int32_t mbt_avcodec_context_set_thread_count(moonbit_value_t obj,
                                             int32_t count) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h) || count < 0) {
    return AVERROR(EINVAL);
  }
  h->ctx->thread_count = count;
  return 0;
}

int32_t mbt_avcodec_context_thread_count(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : ctx->thread_count;
}

int32_t mbt_avcodec_context_set_thread_type(moonbit_value_t obj,
                                            int32_t thread_type) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  if (!mbt_ctx_writable(h) || thread_type < 0) {
    return AVERROR(EINVAL);
  }
  h->ctx->thread_type = thread_type;
  return 0;
}

int32_t mbt_avcodec_context_thread_type(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  return ctx == NULL ? 0 : ctx->thread_type;
}

int32_t mbt_avcodec_context_set_hw_device_ctx(moonbit_value_t obj,
                                              moonbit_value_t dev_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  AVBufferRef *dev_ref =
      dev_obj == NULL ? NULL : (AVBufferRef *)mbt_avutil_hwdevice_ref(dev_obj);
  AVBufferRef *ref;
  if (!mbt_ctx_writable(h) || dev_ref == NULL) {
    return AVERROR(EINVAL);
  }
  ref = av_buffer_ref(dev_ref);
  if (ref == NULL) {
    return AVERROR(ENOMEM);
  }
  av_buffer_unref(&h->ctx->hw_device_ctx);
  h->ctx->hw_device_ctx = ref;
  return 0;
}

int32_t mbt_avcodec_context_set_hw_frames_ctx(moonbit_value_t obj,
                                              moonbit_value_t frames_obj) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(obj);
  AVBufferRef *frames_ref =
      frames_obj == NULL ? NULL
                         : (AVBufferRef *)mbt_avutil_hwframes_ref(frames_obj);
  AVBufferRef *ref;
  if (!mbt_ctx_writable(h) || frames_ref == NULL) {
    return AVERROR(EINVAL);
  }
  ref = av_buffer_ref(frames_ref);
  if (ref == NULL) {
    return AVERROR(ENOMEM);
  }
  av_buffer_unref(&h->ctx->hw_frames_ctx);
  h->ctx->hw_frames_ctx = ref;
  return 0;
}

void *mbt_avcodec_context_hw_frames_ctx(moonbit_value_t obj) {
  AVCodecContext *ctx = mbt_unwrap_context(obj);
  AVBufferRef *ref;
  if (ctx == NULL || ctx->hw_frames_ctx == NULL) {
    return NULL;
  }
  ref = av_buffer_ref(ctx->hw_frames_ctx);
  if (ref == NULL) {
    return NULL;
  }
  return mbt_avutil_wrap_hwframes(ref);
}

/* ------------------------------------------------------------------ */
/* Packet side_data                                                    */
/* ------------------------------------------------------------------ */

int32_t mbt_avcodec_packet_side_data_count(moonbit_value_t obj) {
  AVPacket *pkt = (AVPacket *)mbt_avcodec_packet_ptr(obj);
  return pkt == NULL ? 0 : pkt->side_data_elems;
}

int32_t mbt_avcodec_packet_side_data_type_at(moonbit_value_t obj,
                                             int32_t index) {
  AVPacket *pkt = (AVPacket *)mbt_avcodec_packet_ptr(obj);
  if (pkt == NULL || index < 0 || index >= pkt->side_data_elems) {
    return -1;
  }
  return (int32_t)pkt->side_data[index].type;
}

moonbit_bytes_t mbt_avcodec_packet_side_data_get(moonbit_value_t obj,
                                                 int32_t data_type,
                                                 void *foundbuf) {
  AVPacket *pkt = (AVPacket *)mbt_avcodec_packet_ptr(obj);
  size_t sz = 0;
  uint8_t *ptr;
  if (foundbuf != NULL && Moonbit_array_length(foundbuf) > 0) {
    ((int32_t *)foundbuf)[0] = 0;
  }
  if (pkt == NULL) {
    return moonbit_make_bytes(0, 0);
  }
  ptr = av_packet_get_side_data(pkt, (enum AVPacketSideDataType)data_type, &sz);
  if (ptr == NULL) {
    return moonbit_make_bytes(0, 0);
  }
  if (foundbuf != NULL && Moonbit_array_length(foundbuf) > 0) {
    ((int32_t *)foundbuf)[0] = 1;
  }
  if (sz == 0) {
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)sz);
  memcpy(out, ptr, sz);
  return out;
}

int32_t mbt_avcodec_packet_add_side_data(moonbit_value_t obj, int32_t data_type,
                                         moonbit_bytes_t data) {
  AVPacket *pkt = (AVPacket *)mbt_avcodec_packet_ptr(obj);
  size_t len = mbt_ffmpeg_bytes_len(data);
  uint8_t *dst;
  if (pkt == NULL) {
    return AVERROR(EINVAL);
  }
  dst = av_packet_new_side_data(pkt, (enum AVPacketSideDataType)data_type, len);
  if (dst == NULL) {
    return AVERROR(ENOMEM);
  }
  if (len > 0) {
    memcpy(dst, mbt_ffmpeg_bytes_ptr(data), len);
  }
  return 0;
}

/* ------------------------------------------------------------------ */
/* AVSubtitle decode & encode                                          */
/* ------------------------------------------------------------------ */

static void mbt_sub_put_i32(uint8_t *p, int32_t v) {
  p[0] = (uint8_t)(v & 0xFF);
  p[1] = (uint8_t)((v >> 8) & 0xFF);
  p[2] = (uint8_t)((v >> 16) & 0xFF);
  p[3] = (uint8_t)((v >> 24) & 0xFF);
}

static void mbt_sub_put_i64(uint8_t *p, int64_t v) {
  mbt_sub_put_i32(p, (int32_t)(v & 0xFFFFFFFFLL));
  mbt_sub_put_i32(p + 4, (int32_t)((v >> 32) & 0xFFFFFFFFLL));
}

static int32_t mbt_sub_get_i32(const uint8_t *p) {
  return (int32_t)((uint32_t)p[0] | ((uint32_t)p[1] << 8) |
                   ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24));
}

static int64_t mbt_sub_get_i64(const uint8_t *p) {
  uint64_t lo = (uint32_t)mbt_sub_get_i32(p);
  uint64_t hi = (uint32_t)mbt_sub_get_i32(p + 4);
  return (int64_t)((hi << 32) | lo);
}

moonbit_bytes_t mbt_avcodec_decode_subtitle(moonbit_value_t ctx_obj,
                                            moonbit_value_t pkt_obj,
                                            void *statusbuf) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(ctx_obj);
  AVPacket *pkt = (AVPacket *)mbt_avcodec_packet_ptr(pkt_obj);
  AVSubtitle sub;
  int got_sub = 0;
  int rc;
  if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
    ((int32_t *)statusbuf)[0] = 0;
  }
  if (h == NULL || h->ctx == NULL || !h->opened || pkt == NULL) {
    if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
      ((int32_t *)statusbuf)[0] = AVERROR(EINVAL);
    }
    return moonbit_make_bytes(0, 0);
  }
  memset(&sub, 0, sizeof(sub));
  rc = avcodec_decode_subtitle2(h->ctx, &sub, &got_sub, pkt);
  if (rc < 0) {
    avsubtitle_free(&sub);
    if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
      ((int32_t *)statusbuf)[0] = rc;
    }
    return moonbit_make_bytes(0, 0);
  }
  if (!got_sub) {
    avsubtitle_free(&sub);
    return moonbit_make_bytes(0, 0);
  }
  size_t total = 24;
  for (unsigned i = 0; i < sub.num_rects; i++) {
    AVSubtitleRect *r = sub.rects[i];
    size_t tlen = (r != NULL && r->text != NULL) ? strlen(r->text) : 0;
    size_t alen = (r != NULL && r->ass != NULL) ? strlen(r->ass) : 0;
    total += 28 + tlen + alen;
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)total);
  uint8_t *p = (uint8_t *)out;
  mbt_sub_put_i32(p, (int32_t)sub.format);
  mbt_sub_put_i32(p + 4, (int32_t)sub.start_display_time);
  mbt_sub_put_i32(p + 8, (int32_t)sub.end_display_time);
  mbt_sub_put_i64(p + 12, sub.pts);
  mbt_sub_put_i32(p + 20, (int32_t)sub.num_rects);
  p += 24;
  for (unsigned i = 0; i < sub.num_rects; i++) {
    AVSubtitleRect *r = sub.rects[i];
    int32_t rtype = r == NULL ? 0 : (int32_t)r->type;
    int32_t rx = r == NULL ? 0 : r->x;
    int32_t ry = r == NULL ? 0 : r->y;
    int32_t rw = r == NULL ? 0 : r->w;
    int32_t rh = r == NULL ? 0 : r->h;
    size_t tlen = (r != NULL && r->text != NULL) ? strlen(r->text) : 0;
    size_t alen = (r != NULL && r->ass != NULL) ? strlen(r->ass) : 0;
    mbt_sub_put_i32(p, rtype);
    mbt_sub_put_i32(p + 4, rx);
    mbt_sub_put_i32(p + 8, ry);
    mbt_sub_put_i32(p + 12, rw);
    mbt_sub_put_i32(p + 16, rh);
    mbt_sub_put_i32(p + 20, (int32_t)tlen);
    p += 24;
    if (tlen > 0) {
      memcpy(p, r->text, tlen);
      p += tlen;
    }
    mbt_sub_put_i32(p, (int32_t)alen);
    p += 4;
    if (alen > 0) {
      memcpy(p, r->ass, alen);
      p += alen;
    }
  }
  avsubtitle_free(&sub);
  if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
    ((int32_t *)statusbuf)[0] = 1;
  }
  return out;
}

moonbit_bytes_t mbt_avcodec_encode_subtitle(moonbit_value_t ctx_obj,
                                            moonbit_bytes_t payload,
                                            int32_t max_size,
                                            void *statusbuf) {
  mbt_codec_context_t *h = mbt_unwrap_context_handle(ctx_obj);
  const uint8_t *src = (const uint8_t *)mbt_ffmpeg_bytes_ptr(payload);
  size_t slen = mbt_ffmpeg_bytes_len(payload);
  AVSubtitle sub;
  uint8_t *out_buf = NULL;
  int rc;
  if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
    ((int32_t *)statusbuf)[0] = 0;
  }
  if (h == NULL || h->ctx == NULL || !h->opened || max_size <= 0 || slen < 24) {
    if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
      ((int32_t *)statusbuf)[0] = AVERROR(EINVAL);
    }
    return moonbit_make_bytes(0, 0);
  }
  memset(&sub, 0, sizeof(sub));
  sub.format = (uint16_t)mbt_sub_get_i32(src);
  sub.start_display_time = (uint32_t)mbt_sub_get_i32(src + 4);
  sub.end_display_time = (uint32_t)mbt_sub_get_i32(src + 8);
  sub.pts = mbt_sub_get_i64(src + 12);
  int32_t nrects = mbt_sub_get_i32(src + 20);
  if (nrects < 0) {
    if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
      ((int32_t *)statusbuf)[0] = AVERROR(EINVAL);
    }
    return moonbit_make_bytes(0, 0);
  }
  size_t off = 24;
  if (nrects > 0) {
    sub.rects = (AVSubtitleRect **)av_calloc((size_t)nrects, sizeof(AVSubtitleRect *));
    if (sub.rects == NULL) {
      if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
        ((int32_t *)statusbuf)[0] = AVERROR(ENOMEM);
      }
      return moonbit_make_bytes(0, 0);
    }
    sub.num_rects = (unsigned)nrects;
    for (int32_t i = 0; i < nrects; i++) {
      if (off + 24 > slen) {
        avsubtitle_free(&sub);
        if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
          ((int32_t *)statusbuf)[0] = AVERROR(EINVAL);
        }
        return moonbit_make_bytes(0, 0);
      }
      AVSubtitleRect *r = (AVSubtitleRect *)av_mallocz(sizeof(AVSubtitleRect));
      if (r == NULL) {
        avsubtitle_free(&sub);
        if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
          ((int32_t *)statusbuf)[0] = AVERROR(ENOMEM);
        }
        return moonbit_make_bytes(0, 0);
      }
      sub.rects[i] = r;
      r->type = (enum AVSubtitleType)mbt_sub_get_i32(src + off);
      r->x = mbt_sub_get_i32(src + off + 4);
      r->y = mbt_sub_get_i32(src + off + 8);
      r->w = mbt_sub_get_i32(src + off + 12);
      r->h = mbt_sub_get_i32(src + off + 16);
      int32_t tlen = mbt_sub_get_i32(src + off + 20);
      off += 24;
      if (tlen < 0 || off + (size_t)tlen + 4 > slen) {
        avsubtitle_free(&sub);
        if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
          ((int32_t *)statusbuf)[0] = AVERROR(EINVAL);
        }
        return moonbit_make_bytes(0, 0);
      }
      if (tlen > 0) {
        r->text = (char *)av_malloc((size_t)tlen + 1);
        if (r->text == NULL) {
          avsubtitle_free(&sub);
          if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
            ((int32_t *)statusbuf)[0] = AVERROR(ENOMEM);
          }
          return moonbit_make_bytes(0, 0);
        }
        memcpy(r->text, src + off, (size_t)tlen);
        r->text[tlen] = 0;
      }
      off += (size_t)tlen;
      int32_t alen = mbt_sub_get_i32(src + off);
      off += 4;
      if (alen < 0 || off + (size_t)alen > slen) {
        avsubtitle_free(&sub);
        if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
          ((int32_t *)statusbuf)[0] = AVERROR(EINVAL);
        }
        return moonbit_make_bytes(0, 0);
      }
      if (alen > 0) {
        r->ass = (char *)av_malloc((size_t)alen + 1);
        if (r->ass == NULL) {
          avsubtitle_free(&sub);
          if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
            ((int32_t *)statusbuf)[0] = AVERROR(ENOMEM);
          }
          return moonbit_make_bytes(0, 0);
        }
        memcpy(r->ass, src + off, (size_t)alen);
        r->ass[alen] = 0;
      }
      off += (size_t)alen;
    }
  }
  out_buf = (uint8_t *)av_malloc((size_t)max_size);
  if (out_buf == NULL) {
    avsubtitle_free(&sub);
    if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
      ((int32_t *)statusbuf)[0] = AVERROR(ENOMEM);
    }
    return moonbit_make_bytes(0, 0);
  }
  rc = avcodec_encode_subtitle(h->ctx, out_buf, max_size, &sub);
  avsubtitle_free(&sub);
  if (rc < 0) {
    av_free(out_buf);
    if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
      ((int32_t *)statusbuf)[0] = rc;
    }
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t res = moonbit_make_bytes_raw(rc);
  if (rc > 0) {
    memcpy(res, out_buf, (size_t)rc);
  }
  av_free(out_buf);
  if (statusbuf != NULL && Moonbit_array_length(statusbuf) > 0) {
    ((int32_t *)statusbuf)[0] = rc;
  }
  return res;
}
