/*
 * SwScale glue (port-status: smoke) — context lifecycle + frame scaling.
 *
 * `SwsContext*` ownership follows the AvFormat/glue.c law: the MoonBit
 * value is a `moonbit_make_external_object` payload holding the raw
 * pointer; its finalizer calls sws_freeContext (Class A: direct,
 * non-blocking, no GIL release, no MoonBit upcall). Nullable results
 * cross the ABI as opaque pointers (NULL on failure) and are adopted
 * in MoonBit. Symbol names are SwScale-private (`mbt_sws_*`) so this
 * glue links standalone when a consumer imports SwScale without
 * AvFormat (whose glue defines its own `mbt_ffmpeg_is_null`).
 *
 * Frame access goes through the AvUtil contract (implemented by the
 * AvUtil package, declared here headerless — these are the exact names
 * the MoonBit overlay documents):
 *
 *   void *mbt_avutil_frame_ptr(void *handle);
 *   void *mbt_avutil_frame_plane_data(void *handle, int32_t plane);
 *   int32_t mbt_avutil_frame_plane_linesize(void *handle, int32_t plane);
 *   int32_t mbt_avutil_frame_width(void *handle);
 *   int32_t mbt_avutil_frame_height(void *handle);
 *   int32_t mbt_avutil_frame_format(void *handle);
 *
 * Plane pointers have no MoonBit type, so they are consumed entirely
 * here: `mbt_sws_scale` builds the `sws_scale` plane/stride arrays in C.
 *
 * Error channel: `mbt_sws_get_context` writes the AVERROR code into
 * the caller-owned FixedArray[Int32] `errbuf` (index 0); no globals.
 */

#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <libswscale/swscale.h>
#include <libavutil/pixfmt.h>
#include <moonbit.h>

typedef void *moonbit_value_t;

/* AvUtil Frame contract (see header comment). */
extern void *mbt_avutil_frame_ptr(void *handle);
extern void *mbt_avutil_frame_plane_data(void *handle, int32_t plane);
extern int32_t mbt_avutil_frame_plane_linesize(void *handle, int32_t plane);
extern int32_t mbt_avutil_frame_width(void *handle);
extern int32_t mbt_avutil_frame_height(void *handle);
extern int32_t mbt_avutil_frame_format(void *handle);

/* AVERROR(EINVAL) without depending on errno.h's AVERROR macro shape. */
#define MBT_SWS_EINVAL (-22)

/* ------------------------------------------------------------------ */
/* SwsContext external-object handle                                   */
/* ------------------------------------------------------------------ */

typedef struct {
  SwsContext *ctx;
} mbt_sws_context_t;

static void mbt_sws_context_finalize(void *p) {
  mbt_sws_context_t *h = (mbt_sws_context_t *)p;
  if (h != NULL && h->ctx != NULL) {
    sws_freeContext(h->ctx);
    h->ctx = NULL;
  }
}

static moonbit_value_t mbt_wrap_sws_context(SwsContext *ctx) {
  mbt_sws_context_t *h = (mbt_sws_context_t *)moonbit_make_external_object(
      mbt_sws_context_finalize, sizeof(mbt_sws_context_t));
  h->ctx = ctx;
  return (moonbit_value_t)h;
}

/* Borrowed raw pointer for accessors; NULL after close(). */
static SwsContext *mbt_unwrap(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  return ((mbt_sws_context_t *)obj)->ctx;
}

/*
 * sws_getContext(srcW, srcH, srcFormat, dstW, dstH, dstFormat, flags,
 * NULL, NULL, NULL). Returns a wrapped handle as an opaque pointer
 * (NULL on failure, with *errbuf[0] = AVERROR code).
 */
void *mbt_sws_get_context(int32_t src_w, int32_t src_h, int32_t src_format,
                          int32_t dst_w, int32_t dst_h, int32_t dst_format,
                          int32_t flags, void *errbuf) {
  int32_t *err_slot = errbuf != NULL && Moonbit_array_length(errbuf) > 0
                          ? (int32_t *)errbuf
                          : NULL;
  SwsContext *ctx = sws_getContext(
      (int)src_w, (int)src_h, (enum AVPixelFormat)src_format, (int)dst_w,
      (int)dst_h, (enum AVPixelFormat)dst_format, (int)flags, NULL, NULL,
      NULL);
  if (ctx == NULL) {
    if (err_slot != NULL) {
      *err_slot = MBT_SWS_EINVAL;
    }
    return NULL;
  }
  return mbt_wrap_sws_context(ctx);
}

/* Explicit close: idempotent; the finalizer later sees NULL. */
void mbt_sws_close(moonbit_value_t obj) {
  mbt_sws_context_t *h = (mbt_sws_context_t *)obj;
  if (h != NULL && h->ctx != NULL) {
    sws_freeContext(h->ctx);
    h->ctx = NULL;
  }
}

int32_t mbt_sws_is_null(void *p) {
  return p == NULL ? 1 : 0;
}

/* Reinterpret a non-NULL wrapped handle for the MoonBit side. */
moonbit_value_t mbt_sws_assume_context(void *p) {
  return (moonbit_value_t)p;
}

/*
 * Whole-frame sws_scale. Guards (all EINVAL, checked before any
 * libswscale call): closed/NULL context, NULL or data-less frames,
 * non-positive source height, and frame geometry/format disagreeing
 * with the fixed geometry this legacy context was created for.
 * Returns sws_scale's result: output-slice height (>= 0) on success,
 * negative AVERROR on failure.
 */
int32_t mbt_sws_scale(moonbit_value_t ctx_obj, moonbit_value_t src_obj,
                      moonbit_value_t dst_obj) {
  SwsContext *c = mbt_unwrap(ctx_obj);
  if (c == NULL || src_obj == NULL || dst_obj == NULL) {
    return MBT_SWS_EINVAL;
  }
  if (mbt_avutil_frame_ptr(src_obj) == NULL ||
      mbt_avutil_frame_ptr(dst_obj) == NULL) {
    return MBT_SWS_EINVAL;
  }
  int32_t src_h = mbt_avutil_frame_height(src_obj);
  if (src_h <= 0) {
    return MBT_SWS_EINVAL;
  }
  if (c->src_w > 0 && mbt_avutil_frame_width(src_obj) != c->src_w) {
    return MBT_SWS_EINVAL;
  }
  if (c->src_h > 0 && src_h != c->src_h) {
    return MBT_SWS_EINVAL;
  }
  if (c->dst_w > 0 && mbt_avutil_frame_width(dst_obj) != c->dst_w) {
    return MBT_SWS_EINVAL;
  }
  if (c->dst_h > 0 && mbt_avutil_frame_height(dst_obj) != c->dst_h) {
    return MBT_SWS_EINVAL;
  }
  if (c->src_format != AV_PIX_FMT_NONE &&
      mbt_avutil_frame_format(src_obj) != c->src_format) {
    return MBT_SWS_EINVAL;
  }
  if (c->dst_format != AV_PIX_FMT_NONE &&
      mbt_avutil_frame_format(dst_obj) != c->dst_format) {
    return MBT_SWS_EINVAL;
  }

  const uint8_t *src_slice[4];
  int src_stride[4];
  uint8_t *dst_plane[4];
  int dst_stride[4];
  for (int32_t plane = 0; plane < 4; plane++) {
    src_slice[plane] =
        (const uint8_t *)mbt_avutil_frame_plane_data(src_obj, plane);
    src_stride[plane] = (int)mbt_avutil_frame_plane_linesize(src_obj, plane);
    dst_plane[plane] =
        (uint8_t *)mbt_avutil_frame_plane_data(dst_obj, plane);
    dst_stride[plane] = (int)mbt_avutil_frame_plane_linesize(dst_obj, plane);
  }
  if (src_slice[0] == NULL || dst_plane[0] == NULL) {
    return MBT_SWS_EINVAL;
  }
  return sws_scale(c, src_slice, src_stride, 0, (int)src_h, dst_plane,
                   dst_stride);
}
