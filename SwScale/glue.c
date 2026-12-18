/*
 * SwScale glue (port-status: accepted) — context lifecycle, cached
 * reconfiguration, colorspace, slice/frame scaling.
 *
 * `SwsContext*` is opaque in libswscale 7+ (FFmpeg 6.1+): never read
 * `src_w` / `dst_format` off the C struct. Geometry is stored in the
 * MoonBit external-object payload instead.
 *
 * Ownership follows the AvFormat/glue.c law: the MoonBit value is a
 * `moonbit_make_external_object` payload holding the raw pointer; its
 * finalizer calls sws_freeContext (Class A: direct, non-blocking, no
 * GIL release, no MoonBit upcall). Nullable results cross the ABI as
 * opaque pointers (NULL on failure) and are adopted in MoonBit. Symbol
 * names are SwScale-private (`mbt_sws_*`) so this glue links standalone
 * when a consumer imports SwScale without AvFormat.
 *
 * Frame access goes through the AvUtil contract (implemented by the
 * AvUtil package, declared here headerless):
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

#include <libavutil/error.h>
#include <libavutil/frame.h>
#include <libavutil/pixfmt.h>
#include <libswscale/swscale.h>
#include <moonbit.h>

/* libswscale 7+ only forward-declares `struct SwsContext` (no typedef). */
typedef struct SwsContext SwsContext;

typedef void *moonbit_value_t;

/* AvUtil Frame contract (see header comment). */
extern void *mbt_avutil_frame_ptr(void *handle);
extern void *mbt_avutil_frame_plane_data(void *handle, int32_t plane);
extern int32_t mbt_avutil_frame_plane_linesize(void *handle, int32_t plane);
extern int32_t mbt_avutil_frame_width(void *handle);
extern int32_t mbt_avutil_frame_height(void *handle);
extern int32_t mbt_avutil_frame_format(void *handle);

/* ------------------------------------------------------------------ */
/* SwsContext external-object handle                                   */
/* ------------------------------------------------------------------ */

typedef struct {
  SwsContext *ctx;
  int32_t src_w;
  int32_t src_h;
  int32_t src_format;
  int32_t dst_w;
  int32_t dst_h;
  int32_t dst_format;
  int32_t flags;
} mbt_sws_context_t;

static void mbt_sws_context_finalize(void *p) {
  mbt_sws_context_t *h = (mbt_sws_context_t *)p;
  if (h != NULL && h->ctx != NULL) {
    sws_freeContext(h->ctx);
    h->ctx = NULL;
  }
}

static void mbt_sws_store_geometry(mbt_sws_context_t *h, int32_t src_w,
                                  int32_t src_h, int32_t src_format,
                                  int32_t dst_w, int32_t dst_h,
                                  int32_t dst_format, int32_t flags) {
  h->src_w = src_w;
  h->src_h = src_h;
  h->src_format = src_format;
  h->dst_w = dst_w;
  h->dst_h = dst_h;
  h->dst_format = dst_format;
  h->flags = flags;
}

static moonbit_value_t mbt_wrap_sws_context(SwsContext *ctx, int32_t src_w,
                                            int32_t src_h, int32_t src_format,
                                            int32_t dst_w, int32_t dst_h,
                                            int32_t dst_format, int32_t flags) {
  mbt_sws_context_t *h = (mbt_sws_context_t *)moonbit_make_external_object(
      mbt_sws_context_finalize, sizeof(mbt_sws_context_t));
  h->ctx = ctx;
  mbt_sws_store_geometry(h, src_w, src_h, src_format, dst_w, dst_h, dst_format,
                         flags);
  return (moonbit_value_t)h;
}

static mbt_sws_context_t *mbt_handle(moonbit_value_t obj) {
  return (mbt_sws_context_t *)obj;
}

/* Borrowed raw pointer for accessors; NULL after close(). */
static SwsContext *mbt_unwrap(moonbit_value_t obj) {
  mbt_sws_context_t *h = mbt_handle(obj);
  if (h == NULL) {
    return NULL;
  }
  return h->ctx;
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
      *err_slot = AVERROR(EINVAL);
    }
    return NULL;
  }
  return mbt_wrap_sws_context(ctx, src_w, src_h, src_format, dst_w, dst_h,
                              dst_format, flags);
}

/*
 * sws_getCachedContext on the existing handle: reuse if geometry/flags
 * match, otherwise free and replace the inner pointer in place.
 * Returns 0 on success, a negative AVERROR on failure (handle is left
 * closed if libswscale returns NULL).
 */
int32_t mbt_sws_get_cached_context(moonbit_value_t obj, int32_t src_w,
                                   int32_t src_h, int32_t src_format,
                                   int32_t dst_w, int32_t dst_h,
                                   int32_t dst_format, int32_t flags) {
  mbt_sws_context_t *h = mbt_handle(obj);
  if (h == NULL || h->ctx == NULL) {
    return AVERROR(EINVAL);
  }
  SwsContext *ctx = sws_getCachedContext(
      h->ctx, (int)src_w, (int)src_h, (enum AVPixelFormat)src_format,
      (int)dst_w, (int)dst_h, (enum AVPixelFormat)dst_format, (int)flags, NULL,
      NULL, NULL);
  h->ctx = ctx;
  if (ctx == NULL) {
    return AVERROR(EINVAL);
  }
  mbt_sws_store_geometry(h, src_w, src_h, src_format, dst_w, dst_h, dst_format,
                         flags);
  return 0;
}

/* Explicit close: idempotent; the finalizer later sees NULL. */
void mbt_sws_close(moonbit_value_t obj) {
  mbt_sws_context_t *h = mbt_handle(obj);
  if (h != NULL && h->ctx != NULL) {
    sws_freeContext(h->ctx);
    h->ctx = NULL;
  }
}

int32_t mbt_sws_is_null(void *p) { return p == NULL ? 1 : 0; }

/* Reinterpret a non-NULL wrapped handle for the MoonBit side. */
moonbit_value_t mbt_sws_assume_context(void *p) { return (moonbit_value_t)p; }

int32_t mbt_sws_src_width(moonbit_value_t obj) {
  mbt_sws_context_t *h = mbt_handle(obj);
  return h == NULL || h->ctx == NULL ? 0 : h->src_w;
}

int32_t mbt_sws_src_height(moonbit_value_t obj) {
  mbt_sws_context_t *h = mbt_handle(obj);
  return h == NULL || h->ctx == NULL ? 0 : h->src_h;
}

int32_t mbt_sws_src_format(moonbit_value_t obj) {
  mbt_sws_context_t *h = mbt_handle(obj);
  return h == NULL || h->ctx == NULL ? (int32_t)AV_PIX_FMT_NONE : h->src_format;
}

int32_t mbt_sws_dst_width(moonbit_value_t obj) {
  mbt_sws_context_t *h = mbt_handle(obj);
  return h == NULL || h->ctx == NULL ? 0 : h->dst_w;
}

int32_t mbt_sws_dst_height(moonbit_value_t obj) {
  mbt_sws_context_t *h = mbt_handle(obj);
  return h == NULL || h->ctx == NULL ? 0 : h->dst_h;
}

int32_t mbt_sws_dst_format(moonbit_value_t obj) {
  mbt_sws_context_t *h = mbt_handle(obj);
  return h == NULL || h->ctx == NULL ? (int32_t)AV_PIX_FMT_NONE : h->dst_format;
}

int32_t mbt_sws_flags(moonbit_value_t obj) {
  mbt_sws_context_t *h = mbt_handle(obj);
  return h == NULL || h->ctx == NULL ? 0 : h->flags;
}

int32_t mbt_sws_is_supported_input(int32_t pix_fmt) {
  return sws_isSupportedInput((enum AVPixelFormat)pix_fmt) != 0 ? 1 : 0;
}

int32_t mbt_sws_is_supported_output(int32_t pix_fmt) {
  return sws_isSupportedOutput((enum AVPixelFormat)pix_fmt) != 0 ? 1 : 0;
}

int32_t mbt_sws_is_supported_endianness_conversion(int32_t pix_fmt) {
  return sws_isSupportedEndiannessConversion((enum AVPixelFormat)pix_fmt) != 0
             ? 1
             : 0;
}

int32_t mbt_sws_set_colorspace_details(moonbit_value_t obj, int32_t src_cs,
                                       int32_t src_range, int32_t dst_cs,
                                       int32_t dst_range, int32_t brightness,
                                       int32_t contrast, int32_t saturation) {
  SwsContext *c = mbt_unwrap(obj);
  if (c == NULL) {
    return AVERROR(EINVAL);
  }
  const int *inv = sws_getCoefficients((int)src_cs);
  const int *table = sws_getCoefficients((int)dst_cs);
  if (inv == NULL || table == NULL) {
    return AVERROR(EINVAL);
  }
  int rc = sws_setColorspaceDetails(c, inv, src_range ? 1 : 0, table,
                                    dst_range ? 1 : 0, (int)brightness,
                                    (int)contrast, (int)saturation);
  if (rc < 0) {
    /* libswscale < 7 returns -1 when the conversion has no YUV tables. */
    return rc == -1 ? AVERROR(EINVAL) : (int32_t)rc;
  }
  return 0;
}

static int32_t mbt_sws_fill_planes(moonbit_value_t src_obj,
                                   moonbit_value_t dst_obj,
                                   const uint8_t *src_slice[4], int src_stride[4],
                                   uint8_t *dst_plane[4], int dst_stride[4]) {
  for (int32_t plane = 0; plane < 4; plane++) {
    src_slice[plane] =
        (const uint8_t *)mbt_avutil_frame_plane_data(src_obj, plane);
    src_stride[plane] = (int)mbt_avutil_frame_plane_linesize(src_obj, plane);
    dst_plane[plane] = (uint8_t *)mbt_avutil_frame_plane_data(dst_obj, plane);
    dst_stride[plane] = (int)mbt_avutil_frame_plane_linesize(dst_obj, plane);
  }
  if (src_slice[0] == NULL || dst_plane[0] == NULL) {
    return AVERROR(EINVAL);
  }
  return 0;
}

/*
 * Slice `sws_scale`. Guards (all EINVAL, checked before any libswscale
 * call): closed/NULL context, NULL or data-less frames, non-positive
 * slice height, slice past the source, and frame geometry/format
 * disagreeing with the geometry this context was created (or last
 * cached) for. Returns sws_scale's result: output-slice height (>= 0)
 * on success, negative AVERROR on failure.
 */
int32_t mbt_sws_scale(moonbit_value_t ctx_obj, moonbit_value_t src_obj,
                      moonbit_value_t dst_obj, int32_t src_slice_y,
                      int32_t src_slice_h) {
  mbt_sws_context_t *h = mbt_handle(ctx_obj);
  if (h == NULL || h->ctx == NULL || src_obj == NULL || dst_obj == NULL) {
    return AVERROR(EINVAL);
  }
  if (mbt_avutil_frame_ptr(src_obj) == NULL ||
      mbt_avutil_frame_ptr(dst_obj) == NULL) {
    return AVERROR(EINVAL);
  }
  int32_t src_h = mbt_avutil_frame_height(src_obj);
  if (src_h <= 0 || src_slice_h <= 0 || src_slice_y < 0 ||
      src_slice_y > src_h - src_slice_h) {
    return AVERROR(EINVAL);
  }
  if (h->src_w > 0 && mbt_avutil_frame_width(src_obj) != h->src_w) {
    return AVERROR(EINVAL);
  }
  if (h->src_h > 0 && src_h != h->src_h) {
    return AVERROR(EINVAL);
  }
  if (h->dst_w > 0 && mbt_avutil_frame_width(dst_obj) != h->dst_w) {
    return AVERROR(EINVAL);
  }
  if (h->dst_h > 0 && mbt_avutil_frame_height(dst_obj) != h->dst_h) {
    return AVERROR(EINVAL);
  }
  if (h->src_format != (int32_t)AV_PIX_FMT_NONE &&
      mbt_avutil_frame_format(src_obj) != h->src_format) {
    return AVERROR(EINVAL);
  }
  if (h->dst_format != (int32_t)AV_PIX_FMT_NONE &&
      mbt_avutil_frame_format(dst_obj) != h->dst_format) {
    return AVERROR(EINVAL);
  }

  const uint8_t *src_slice[4];
  int src_stride[4];
  uint8_t *dst_plane[4];
  int dst_stride[4];
  int32_t fill = mbt_sws_fill_planes(src_obj, dst_obj, src_slice, src_stride,
                                     dst_plane, dst_stride);
  if (fill < 0) {
    return fill;
  }
  return sws_scale(h->ctx, src_slice, src_stride, (int)src_slice_y,
                   (int)src_slice_h, dst_plane, dst_stride);
}

/*
 * `sws_scale_frame`: Frame-to-Frame scale. Destination buffers may be
 * unallocated (the scaler allocates them). Source must already have
 * plane data. Geometry is checked against the cached context params
 * when those are set (legacy getContext contexts).
 */
int32_t mbt_sws_scale_frame(moonbit_value_t ctx_obj, moonbit_value_t dst_obj,
                            moonbit_value_t src_obj) {
  mbt_sws_context_t *h = mbt_handle(ctx_obj);
  if (h == NULL || h->ctx == NULL || src_obj == NULL || dst_obj == NULL) {
    return AVERROR(EINVAL);
  }
  AVFrame *src = (AVFrame *)mbt_avutil_frame_ptr(src_obj);
  AVFrame *dst = (AVFrame *)mbt_avutil_frame_ptr(dst_obj);
  if (src == NULL || dst == NULL) {
    return AVERROR(EINVAL);
  }
  if (src->data[0] == NULL || src->width <= 0 || src->height <= 0) {
    return AVERROR(EINVAL);
  }
  if (h->src_w > 0 && src->width != h->src_w) {
    return AVERROR(EINVAL);
  }
  if (h->src_h > 0 && src->height != h->src_h) {
    return AVERROR(EINVAL);
  }
  if (h->src_format != (int32_t)AV_PIX_FMT_NONE &&
      src->format != h->src_format) {
    return AVERROR(EINVAL);
  }
  if (dst->data[0] != NULL) {
    if (h->dst_w > 0 && dst->width != h->dst_w) {
      return AVERROR(EINVAL);
    }
    if (h->dst_h > 0 && dst->height != h->dst_h) {
      return AVERROR(EINVAL);
    }
    if (h->dst_format != (int32_t)AV_PIX_FMT_NONE &&
        dst->format != h->dst_format) {
      return AVERROR(EINVAL);
    }
  } else {
    if (dst->width <= 0) {
      dst->width = h->dst_w;
    }
    if (dst->height <= 0) {
      dst->height = h->dst_h;
    }
    if (dst->format == AV_PIX_FMT_NONE) {
      dst->format = h->dst_format;
    }
  }
  return sws_scale_frame(h->ctx, dst, src);
}
