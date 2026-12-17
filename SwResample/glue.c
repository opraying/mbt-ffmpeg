/*
 * SwResample glue (day-one slice) — audio resampling/format conversion.
 *
 * `SwrContext*` ownership follows the AvFormat/glue.c law: the MoonBit
 * value is a `moonbit_make_external_object` payload holding the raw
 * pointer; its finalizer calls swr_free (Class A: direct, non-blocking,
 * no GIL release, no MoonBit upcall — the 4-tier finalizer law in
 * docs/ARCHITECTURE.md). It is deliberately NOT a `#external` MoonBit
 * type: that would suppress the decref that runs the finalizer.
 * Nullable results cross the ABI as the `#external` NullableContext
 * pointer and are adopted in MoonBit.
 *
 * Frames are AvUtil-owned (`@AvUtil.Frame`): the input handle is
 * unwrapped through the cross-package contract `mbt_avutil_frame_ptr`,
 * output frames are allocated raw via `mbt_avutil_frame_new_raw` and
 * adopted on the MoonBit side via `mbt_avutil_wrap_frame` (the same
 * adopt pattern AvUtil uses internally). No frame handle type is
 * redefined here.
 *
 * Struct fields (AVFrame nb_samples/format/sample_rate/ch_layout) are
 * read/written here in C, never via a MoonBit-side struct layout:
 * layouts differ across FFmpeg versions and ABIs.
 *
 * Error channel: `mbt_swresample_open` / `mbt_swresample_convert` /
 * `mbt_swresample_flush` write the AVERROR code into the caller-owned
 * FixedArray[Int32] `errbuf` (index 0); 0 means "no error" (for
 * convert/flush: no output produced yet, the resampler buffered the
 * input). No globals.
 */

#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <libswresample/swresample.h>
#include <libavutil/frame.h>
#include <moonbit.h>

typedef void *moonbit_value_t;

extern moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s);

/* AvUtil cross-package frame contract (AvUtil/glue.c). */
extern void *mbt_avutil_frame_ptr(moonbit_value_t handle);
extern void *mbt_avutil_frame_new_raw(void);

/* ------------------------------------------------------------------ */
/* Context external-object handle                                      */
/* ------------------------------------------------------------------ */

typedef struct {
  SwrContext *ctx;
  /* Conversion parameters, retained so convert/flush can configure the
   * output frame without trusting a MoonBit-side layout. */
  uint64_t in_layout;
  int32_t in_fmt;
  int32_t in_rate;
  uint64_t out_layout;
  int32_t out_fmt;
  int32_t out_rate;
} mbt_swr_context_t;

static void mbt_swr_context_finalize(void *p) {
  mbt_swr_context_t *h = (mbt_swr_context_t *)p;
  if (h != NULL && h->ctx != NULL) {
    swr_free(&h->ctx);
    h->ctx = NULL;
  }
}

static moonbit_value_t mbt_wrap_context(mbt_swr_context_t *init) {
  mbt_swr_context_t *h = (mbt_swr_context_t *)moonbit_make_external_object(
      mbt_swr_context_finalize, sizeof(mbt_swr_context_t));
  *h = *init;
  return (moonbit_value_t)h;
}

/* Borrowed handle; NULL after close(). */
static mbt_swr_context_t *mbt_unwrap_context(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  mbt_swr_context_t *h = (mbt_swr_context_t *)obj;
  return h->ctx != NULL ? h : NULL;
}

static void mbt_swr_set_err(void *errbuf, int32_t code) {
  if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
    ((int32_t *)errbuf)[0] = code;
  }
}

/*
 * Modern constructor (libswresample >= 5): swr_alloc_set_opts2 builds
 * the AVChannelLayouts from the UInt64 channel masks, then swr_init.
 * The removed swr_alloc_set_opts is never called. On failure the
 * context is freed (by swr_alloc_set_opts2 itself, or here after a
 * failed swr_init) and NULL is returned with *errbuf[0] = AVERROR.
 */
void *mbt_swresample_open(uint64_t in_layout, int32_t in_fmt, int32_t in_rate,
                          uint64_t out_layout, int32_t out_fmt,
                          int32_t out_rate, void *errbuf) {
  AVChannelLayout in_ch;
  AVChannelLayout out_ch;
  int ret = av_channel_layout_from_mask(&in_ch, in_layout);
  if (ret < 0) {
    mbt_swr_set_err(errbuf, ret);
    return NULL;
  }
  ret = av_channel_layout_from_mask(&out_ch, out_layout);
  if (ret < 0) {
    av_channel_layout_uninit(&in_ch);
    mbt_swr_set_err(errbuf, ret);
    return NULL;
  }
  SwrContext *swr = NULL;
  /* Argument order: out_* first, then in_* (see swresample.h). */
  ret = swr_alloc_set_opts2(&swr, &out_ch, (enum AVSampleFormat)out_fmt,
                            out_rate, &in_ch, (enum AVSampleFormat)in_fmt,
                            in_rate, 0, NULL);
  av_channel_layout_uninit(&in_ch);
  av_channel_layout_uninit(&out_ch);
  if (ret < 0) {
    /* swr_alloc_set_opts2 frees the context and NULLs *ps on error. */
    mbt_swr_set_err(errbuf, ret);
    return NULL;
  }
  ret = swr_init(swr);
  if (ret < 0) {
    swr_free(&swr);
    mbt_swr_set_err(errbuf, ret);
    return NULL;
  }
  mbt_swr_context_t init = {0};
  init.ctx = swr;
  init.in_layout = in_layout;
  init.in_fmt = in_fmt;
  init.in_rate = in_rate;
  init.out_layout = out_layout;
  init.out_fmt = out_fmt;
  init.out_rate = out_rate;
  return mbt_wrap_context(&init);
}

/* Explicit close: idempotent; the finalizer later sees NULL. */
void mbt_swresample_close(moonbit_value_t obj) {
  mbt_swr_context_t *h = (mbt_swr_context_t *)obj;
  if (h != NULL && h->ctx != NULL) {
    swr_free(&h->ctx);
    h->ctx = NULL;
  }
}

int32_t mbt_swresample_is_null(void *p) {
  return p == NULL ? 1 : 0;
}

/* Reinterpret a non-NULL wrapped handle for the MoonBit side. */
moonbit_value_t mbt_swresample_assume_context(void *p) {
  return (moonbit_value_t)p;
}

/* Delay of the next input sample in 1/base units (swr_get_delay). */
int64_t mbt_swresample_get_delay(moonbit_value_t obj, int64_t base) {
  mbt_swr_context_t *h = mbt_unwrap_context(obj);
  if (h == NULL) {
    return 0;
  }
  return swr_get_delay(h->ctx, base);
}

/*
 * Upper bound on the samples the next convert call will output for
 * `in_samples` input samples (swr_get_out_samples); negative on error
 * (e.g. EINVAL on a closed context).
 */
int32_t mbt_swresample_get_out_samples(moonbit_value_t obj,
                                       int32_t in_samples) {
  mbt_swr_context_t *h = mbt_unwrap_context(obj);
  if (h == NULL) {
    return -22; /* AVERROR(EINVAL) */
  }
  return swr_get_out_samples(h->ctx, in_samples);
}

/* ------------------------------------------------------------------ */
/* Conversion                                                          */
/* ------------------------------------------------------------------ */

/*
 * Shared convert/flush core. `in` is borrowed (may be NULL when
 * flushing); the output frame is freshly allocated raw via the AvUtil
 * contract and its ownership passes to the caller on success. Returns
 * the raw AVFrame*, or NULL with *errbuf[0] set: negative = AVERROR,
 * 0 = no output yet (input fully buffered, or flush exhausted).
 */
static void *mbt_swr_convert_impl(mbt_swr_context_t *h, AVFrame *in,
                                  void *errbuf) {
  int32_t in_samples = in != NULL ? in->nb_samples : 0;
  int est = swr_get_out_samples(h->ctx, in_samples);
  if (est < 0) {
    mbt_swr_set_err(errbuf, est);
    return NULL;
  }
  if (est == 0) {
    mbt_swr_set_err(errbuf, 0);
    return NULL;
  }
  AVFrame *out = (AVFrame *)mbt_avutil_frame_new_raw();
  if (out == NULL) {
    mbt_swr_set_err(errbuf, -12); /* AVERROR(ENOMEM) */
    return NULL;
  }
  int ret = av_channel_layout_from_mask(&out->ch_layout, h->out_layout);
  if (ret < 0) {
    av_frame_free(&out);
    mbt_swr_set_err(errbuf, ret);
    return NULL;
  }
  out->format = h->out_fmt;
  out->sample_rate = h->out_rate;
  out->nb_samples = est;
  ret = av_frame_get_buffer(out, 0);
  if (ret < 0) {
    av_frame_free(&out);
    mbt_swr_set_err(errbuf, ret);
    return NULL;
  }
  ret = swr_convert_frame(h->ctx, out, in);
  if (ret < 0) {
    av_frame_free(&out);
    mbt_swr_set_err(errbuf, ret);
    return NULL;
  }
  if (out->nb_samples <= 0) {
    /* Resampler buffered everything: report "no output yet". */
    av_frame_free(&out);
    mbt_swr_set_err(errbuf, 0);
    return NULL;
  }
  mbt_swr_set_err(errbuf, 0);
  return (void *)out;
}

void *mbt_swresample_convert(moonbit_value_t ctx_obj, moonbit_value_t src_obj,
                             void *errbuf) {
  mbt_swr_context_t *h = mbt_unwrap_context(ctx_obj);
  AVFrame *in = src_obj != NULL ? (AVFrame *)mbt_avutil_frame_ptr(src_obj) : NULL;
  if (h == NULL || in == NULL) {
    mbt_swr_set_err(errbuf, -22); /* AVERROR(EINVAL) */
    return NULL;
  }
  return mbt_swr_convert_impl(h, in, errbuf);
}

/*
 * EOF/flush path: drain the resampler delay/FIFO via swr_convert_frame
 * with a NULL input. Call repeatedly until NULL is returned with
 * *errbuf[0] == 0 (stream exhausted).
 */
void *mbt_swresample_flush(moonbit_value_t ctx_obj, void *errbuf) {
  mbt_swr_context_t *h = mbt_unwrap_context(ctx_obj);
  if (h == NULL) {
    mbt_swr_set_err(errbuf, -22); /* AVERROR(EINVAL) */
    return NULL;
  }
  return mbt_swr_convert_impl(h, NULL, errbuf);
}

/* ------------------------------------------------------------------ */
/* Audio frame preparation (until AvUtil gains ch_layout/get_buffer)   */
/* ------------------------------------------------------------------ */

/*
 * Attach `layout_mask` (AVChannelLayout from mask) to the frame and
 * allocate its sample buffers with av_frame_get_buffer, zero-filled
 * (silence) for deterministic contents. The frame's nb_samples /
 * format / sample_rate must already be set (AvUtil setters). Returns
 * 0 on success, AVERROR(EINVAL) on a closed frame, or the libav error.
 */
int32_t mbt_swresample_prepare_audio_frame(moonbit_value_t frame_obj,
                                           uint64_t layout_mask) {
  AVFrame *f =
      frame_obj != NULL ? (AVFrame *)mbt_avutil_frame_ptr(frame_obj) : NULL;
  if (f == NULL) {
    return -22; /* AVERROR(EINVAL) */
  }
  if (f->buf[0] != NULL) {
    av_frame_unref(f);
  }
  av_channel_layout_uninit(&f->ch_layout);
  int ret = av_channel_layout_from_mask(&f->ch_layout, layout_mask);
  if (ret < 0) {
    return ret;
  }
  ret = av_frame_get_buffer(f, 0);
  if (ret < 0) {
    return ret;
  }
  for (int i = 0; i < 8; i++) {
    if (f->data[i] != NULL && f->linesize[i] > 0 && f->nb_samples > 0) {
      memset(f->data[i], 0,
             (size_t)f->linesize[i] * (size_t)f->nb_samples);
    }
  }
  return 0;
}

/* ------------------------------------------------------------------ */
/* Version / configuration                                             */
/* ------------------------------------------------------------------ */

moonbit_bytes_t mbt_swresample_configuration_bytes(void) {
  return mbt_ffmpeg_copy_cstring(swresample_configuration());
}
