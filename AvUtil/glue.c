/*
 * AvUtil glue: only what cannot be linked directly.
 *
 *  - av_rescale_q is `static inline` in libavutil/rational.h, so there is
 *    no exported symbol to call from MoonBit; the shim forwards to it with
 *    an explicit AVRational{num, den} pair per side.
 *  - avutil_configuration() returns a libav-owned `const char*`; copy it
 *    into fresh MoonBit Bytes via FfmpegRuntime's helper (declared here,
 *    headerless, same convention as mbt-linux/LinuxRuntime).
 *  - AVFrame / AVDictionary handles follow the AvFormat/glue.c pattern
 *    exactly: a `moonbit_make_external_object` payload holding the raw
 *    pointer, a Class-A finalizer (`av_frame_free` / `av_dict_free` —
 *    direct, non-blocking, no MoonBit upcall), explicit idempotent
 *    `close()` entry points that null the slot so close-then-drop is
 *    safe, and nullable raw results adopted in MoonBit. Struct fields
 *    (width/height/format/data/linesize/...) are read/written here in C,
 *    never via a MoonBit-side struct layout.
 *
 * Cross-package C contracts (other packages' glue links these exact
 * symbols; do not rename):
 *  - `void *mbt_avutil_frame_ptr(moonbit_value_t handle)` — borrowed raw
 *    `AVFrame*`, or NULL when the handle is closed/null.
 *  - `moonbit_value_t mbt_avutil_wrap_frame(void *avframe)` — takes
 *    ownership of an `av_frame_alloc`-class pointer; the returned
 *    external object's finalizer frees it. NULL in -> NULL out (callers
 *    must check `mbt_avutil_frame_is_null` first if NULL is possible).
 *  - `void *mbt_avutil_frame_new_raw(void)` — `av_frame_alloc()` unwrapped.
 *  - `int32_t mbt_avutil_frame_is_null(void *nullable)` — 1 iff NULL.
 */

#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <libavutil/audio_fifo.h>
#include <libavutil/avutil.h>
#include <libavutil/channel_layout.h>
#include <libavutil/dict.h>
#include <libavutil/error.h>
#include <libavutil/frame.h>
#include <libavutil/pixdesc.h>
#include <libavutil/hwcontext.h>
#include <libavutil/log.h>
#include <libavutil/pixfmt.h>
#include <libavutil/rational.h>
#include <libavutil/samplefmt.h>
#include <moonbit.h>

typedef void *moonbit_value_t;

extern moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s);
extern char *mbt_ffmpeg_path_to_cstr(moonbit_bytes_t b, char *stack_buf,
                                     size_t stack_cap, int *heap_flag,
                                     int32_t *errnum);
extern void mbt_ffmpeg_free_cstr(char *p, int heap_flag);
extern size_t mbt_ffmpeg_bytes_len(moonbit_bytes_t b);

moonbit_bytes_t mbt_avutil_configuration_bytes(void) {
  return mbt_ffmpeg_copy_cstring(avutil_configuration());
}

moonbit_bytes_t mbt_avutil_license_bytes(void) {
  return mbt_ffmpeg_copy_cstring(avutil_license());
}

int64_t mbt_avutil_rescale_q(int64_t a, int64_t b_num, int64_t b_den,
                             int64_t c_num, int64_t c_den) {
  AVRational b = { (int)b_num, (int)b_den };
  AVRational c = { (int)c_num, (int)c_den };
  return av_rescale_q(a, b, c);
}

/* ------------------------------------------------------------------ */
/* Frame external-object handle                                        */
/* ------------------------------------------------------------------ */

typedef struct {
  AVFrame *frame;
  int32_t last_plane_ok;
} mbt_avutil_frame_t;

static void mbt_avutil_frame_finalize(void *p) {
  mbt_avutil_frame_t *h = (mbt_avutil_frame_t *)p;
  if (h != NULL && h->frame != NULL) {
    av_frame_free(&h->frame); /* Class A: direct, non-blocking */
    h->frame = NULL;
  }
}

static AVFrame *mbt_avutil_unwrap_frame(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  return ((mbt_avutil_frame_t *)obj)->frame;
}

/* Cross-package contract: borrowed raw AVFrame*, NULL if closed/null. */
void *mbt_avutil_frame_ptr(moonbit_value_t handle) {
  return (void *)mbt_avutil_unwrap_frame(handle);
}

/* Cross-package contract: takes ownership of `avframe`. */
moonbit_value_t mbt_avutil_wrap_frame(void *avframe) {
  if (avframe == NULL) {
    return NULL;
  }
  mbt_avutil_frame_t *h = (mbt_avutil_frame_t *)moonbit_make_external_object(
      mbt_avutil_frame_finalize, sizeof(mbt_avutil_frame_t));
  h->frame = (AVFrame *)avframe;
  h->last_plane_ok = 0;
  return (moonbit_value_t)h;
}

/* Cross-package contract: av_frame_alloc(), unwrapped (may be NULL). */
void *mbt_avutil_frame_new_raw(void) { return (void *)av_frame_alloc(); }

/* Cross-package contract: 1 iff the raw pointer is NULL. */
int32_t mbt_avutil_frame_is_null(void *nullable) {
  return nullable == NULL ? 1 : 0;
}

/* Adopt a freshly allocated raw frame (NULL if av_frame_alloc failed). */
moonbit_value_t mbt_avutil_frame_new(void) {
  return mbt_avutil_wrap_frame(mbt_avutil_frame_new_raw());
}

/* Explicit free: idempotent; the finalizer later sees NULL. */
void mbt_avutil_frame_close(moonbit_value_t obj) {
  mbt_avutil_frame_t *h = (mbt_avutil_frame_t *)obj;
  if (h != NULL && h->frame != NULL) {
    av_frame_free(&h->frame);
    h->frame = NULL;
  }
}

void mbt_avutil_frame_unref(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    av_frame_unref(frame);
  }
}

int32_t mbt_avutil_frame_ref(moonbit_value_t dst, moonbit_value_t src) {
  AVFrame *d = mbt_avutil_unwrap_frame(dst);
  AVFrame *s = mbt_avutil_unwrap_frame(src);
  if (d == NULL || s == NULL) {
    return -22; /* AVERROR(EINVAL) */
  }
  return av_frame_ref(d, s);
}

int32_t mbt_avutil_frame_get_buffer(moonbit_value_t obj, int32_t align) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame == NULL) {
    return -22; /* AVERROR(EINVAL) */
  }
  return av_frame_get_buffer(frame, align);
}

int32_t mbt_avutil_frame_make_writable(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame == NULL) {
    return -22; /* AVERROR(EINVAL) */
  }
  return av_frame_make_writable(frame);
}

int32_t mbt_avutil_frame_is_writable(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame != NULL ? av_frame_is_writable(frame) : 0;
}

/* Field accessors (closed handle reads as the zero-frame defaults). */
int32_t mbt_avutil_frame_width(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : frame->width;
}

int32_t mbt_avutil_frame_height(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : frame->height;
}

int32_t mbt_avutil_frame_format(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? (int32_t)AV_PIX_FMT_NONE : (int32_t)frame->format;
}

int32_t mbt_avutil_frame_nb_samples(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : frame->nb_samples;
}

int32_t mbt_avutil_frame_sample_rate(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : frame->sample_rate;
}

void mbt_avutil_frame_set_width(moonbit_value_t obj, int32_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->width = v;
  }
}

void mbt_avutil_frame_set_height(moonbit_value_t obj, int32_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->height = v;
  }
}

void mbt_avutil_frame_set_format(moonbit_value_t obj, int32_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->format = (enum AVPixelFormat)v;
  }
}

void mbt_avutil_frame_set_nb_samples(moonbit_value_t obj, int32_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->nb_samples = v;
  }
}

void mbt_avutil_frame_set_sample_rate(moonbit_value_t obj, int32_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->sample_rate = v;
  }
}

/* Plane accessors for SwScale-style consumers: borrowed raw plane
 * pointers (NULL when closed or index out of range) and linesizes. */
void *mbt_avutil_frame_plane_data(moonbit_value_t obj, int32_t index) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame == NULL || index < 0 || index >= AV_NUM_DATA_POINTERS) {
    return NULL;
  }
  return (void *)frame->data[index];
}

int32_t mbt_avutil_frame_plane_linesize(moonbit_value_t obj, int32_t index) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame == NULL || index < 0 || index >= AV_NUM_DATA_POINTERS) {
    return 0;
  }
  return frame->linesize[index];
}

/* ------------------------------------------------------------------ */
/* Dictionary external-object handle (string -> string)                */
/* ------------------------------------------------------------------ */

typedef struct {
  AVDictionary *dict;
} mbt_avutil_dict_t;

static void mbt_avutil_dict_finalize(void *p) {
  mbt_avutil_dict_t *h = (mbt_avutil_dict_t *)p;
  if (h != NULL && h->dict != NULL) {
    av_dict_free(&h->dict); /* Class A: direct, non-blocking */
    h->dict = NULL;
  }
}

static AVDictionary *mbt_avutil_unwrap_dict(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  return ((mbt_avutil_dict_t *)obj)->dict;
}

/* Empty dictionary: the C slot starts NULL (av_dict_set allocates). */
moonbit_value_t mbt_avutil_dict_new(void) {
  mbt_avutil_dict_t *h = (mbt_avutil_dict_t *)moonbit_make_external_object(
      mbt_avutil_dict_finalize, sizeof(mbt_avutil_dict_t));
  h->dict = NULL;
  return (moonbit_value_t)h;
}

/* Explicit free: idempotent; the finalizer later sees NULL. */
void mbt_avutil_dict_close(moonbit_value_t obj) {
  mbt_avutil_dict_t *h = (mbt_avutil_dict_t *)obj;
  if (h != NULL && h->dict != NULL) {
    av_dict_free(&h->dict);
    h->dict = NULL;
  }
}

int32_t mbt_avutil_dict_set(moonbit_value_t obj, moonbit_bytes_t key,
                            moonbit_bytes_t value) {
  mbt_avutil_dict_t *h = (mbt_avutil_dict_t *)obj;
  if (h == NULL) {
    return -22; /* AVERROR(EINVAL) */
  }
  char kstack[256];
  char vstack[256];
  int kheap = 0;
  int vheap = 0;
  int32_t errnum = 0;
  char *k = mbt_ffmpeg_path_to_cstr(key, kstack, sizeof(kstack), &kheap,
                                    &errnum);
  if (k == NULL) {
    return errnum;
  }
  char *v = mbt_ffmpeg_path_to_cstr(value, vstack, sizeof(vstack), &vheap,
                                    &errnum);
  if (v == NULL) {
    mbt_ffmpeg_free_cstr(k, kheap);
    return errnum;
  }
  /* flags=0: av_dict_set strdup's both strings, so the C buffers die here. */
  int32_t ret = av_dict_set(&h->dict, k, v, 0);
  mbt_ffmpeg_free_cstr(k, kheap);
  mbt_ffmpeg_free_cstr(v, vheap);
  return ret;
}

/* Writes 1/0 (found/not-found) into the caller-owned FixedArray[Int32]
 * foundbuf index 0 — same out-channel shape as AvFormat's errbuf — and
 * returns a copied value (empty Bytes when not found). */
moonbit_bytes_t mbt_avutil_dict_get(moonbit_value_t obj, moonbit_bytes_t key,
                                    void *foundbuf) {
  int32_t *found_slot = foundbuf != NULL && Moonbit_array_length(foundbuf) > 0
                            ? (int32_t *)foundbuf
                            : NULL;
  if (found_slot != NULL) {
    *found_slot = 0;
  }
  AVDictionary *dict = mbt_avutil_unwrap_dict(obj);
  char kstack[256];
  int kheap = 0;
  int32_t errnum = 0;
  char *k = mbt_ffmpeg_path_to_cstr(key, kstack, sizeof(kstack), &kheap,
                                    &errnum);
  if (k == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  const AVDictionaryEntry *entry = av_dict_get(dict, k, NULL, 0);
  mbt_ffmpeg_free_cstr(k, kheap);
  if (entry == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  if (found_slot != NULL) {
    *found_slot = 1;
  }
  return mbt_ffmpeg_copy_cstring(entry->value);
}

int32_t mbt_avutil_dict_count(moonbit_value_t obj) {
  AVDictionary *dict = mbt_avutil_unwrap_dict(obj);
  return dict == NULL ? 0 : av_dict_count(dict);
}

/* ------------------------------------------------------------------ */
/* Safe Bytes-based plane accessors (no raw pointers exposed to MBT).  */
/* ------------------------------------------------------------------ */

extern const void *mbt_ffmpeg_bytes_ptr(moonbit_bytes_t b);
extern size_t mbt_ffmpeg_bytes_len(moonbit_bytes_t b);

int32_t mbt_avutil_frame_has_plane(moonbit_value_t obj, int32_t index) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame == NULL || index < 0 || index >= AV_NUM_DATA_POINTERS) {
    return 0;
  }
  return frame->data[index] != NULL ? 1 : 0;
}

moonbit_bytes_t mbt_avutil_frame_plane_bytes(moonbit_value_t obj, int32_t index,
                                             int32_t length) {
  mbt_avutil_frame_t *h = (mbt_avutil_frame_t *)obj;
  if (h != NULL) {
    h->last_plane_ok = 0;
  }
  AVFrame *frame = h != NULL ? h->frame : NULL;
  if (frame == NULL || index < 0 || index >= AV_NUM_DATA_POINTERS ||
      frame->data[index] == NULL || length < 0) {
    return moonbit_make_bytes_raw(0);
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw(length);
  if (out == NULL) {
    return moonbit_make_bytes_raw(0);
  }
  if (length > 0) {
    memcpy(out, frame->data[index], (size_t)length);
  }
  h->last_plane_ok = 1;
  return out;
}

int32_t mbt_avutil_frame_last_plane_ok(moonbit_value_t obj) {
  mbt_avutil_frame_t *h = (mbt_avutil_frame_t *)obj;
  return h != NULL ? h->last_plane_ok : 0;
}

static int32_t mbt_avutil_compute_plane_size(const AVFrame *frame,
                                             int32_t index) {
  if (frame == NULL || index < 0 || index >= AV_NUM_DATA_POINTERS ||
      frame->data[index] == NULL) {
    return AVERROR(EINVAL);
  }
  int ls = frame->linesize[index];
  if (ls <= 0) {
    return AVERROR(EINVAL);
  }
  int32_t n;
  if (frame->nb_samples > 0 || frame->height <= 0) {
    n = (int32_t)ls;
  } else {
    int h = frame->height;
    const AVPixFmtDescriptor *desc =
        av_pix_fmt_desc_get((enum AVPixelFormat)frame->format);
    if (desc != NULL && index > 0) {
      h = AV_CEIL_RSHIFT(frame->height, desc->log2_chroma_h);
    }
    if (h <= 0) {
      return AVERROR(EINVAL);
    }
    n = (int32_t)(ls * h);
  }
  if (frame->buf[index] != NULL && (size_t)n > (size_t)frame->buf[index]->size) {
    n = (int32_t)frame->buf[index]->size;
  }
  return n;
}

int32_t mbt_avutil_frame_plane_size(moonbit_value_t obj, int32_t index) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return mbt_avutil_compute_plane_size(frame, index);
}

int32_t mbt_avutil_frame_read_plane_into(moonbit_value_t obj, int32_t index,
                                         uint8_t *dst, int32_t dst_len) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  int32_t n = mbt_avutil_compute_plane_size(frame, index);
  if (n < 0) {
    return n;
  }
  if (dst == NULL || dst_len < n) {
    return AVERROR(EINVAL);
  }
  if (n > 0) {
    memcpy(dst, frame->data[index], (size_t)n);
  }
  return n;
}

int32_t mbt_avutil_frame_copy_plane_from(moonbit_value_t obj, int32_t index,
                                         moonbit_bytes_t src) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame == NULL || index < 0 || index >= AV_NUM_DATA_POINTERS ||
      frame->data[index] == NULL) {
    return AVERROR(EINVAL);
  }
  if (!av_frame_is_writable(frame)) {
    int rc = av_frame_make_writable(frame);
    if (rc < 0) {
      return rc;
    }
  }
  size_t n = mbt_ffmpeg_bytes_len(src);
  if (frame->buf[index] != NULL && n > (size_t)frame->buf[index]->size) {
    return AVERROR(EINVAL);
  }
  if (n > 0) {
    memcpy(frame->data[index], mbt_ffmpeg_bytes_ptr(src), n);
  }
  return 0;
}

/* ------------------------------------------------------------------ */
/* Frame extra field accessors (FFmpeg 6.1 / 7 / 8 / 9 compatible)     */
/* ------------------------------------------------------------------ */

int64_t mbt_avutil_frame_pts(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : frame->pts;
}

void mbt_avutil_frame_set_pts(moonbit_value_t obj, int64_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->pts = v;
  }
}

int64_t mbt_avutil_frame_pkt_dts(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : frame->pkt_dts;
}

void mbt_avutil_frame_set_pkt_dts(moonbit_value_t obj, int64_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->pkt_dts = v;
  }
}

int64_t mbt_avutil_frame_duration(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : frame->duration;
}

void mbt_avutil_frame_set_duration(moonbit_value_t obj, int64_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->duration = v;
  }
}

int64_t mbt_avutil_frame_time_base_num(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : (int64_t)frame->time_base.num;
}

int64_t mbt_avutil_frame_time_base_den(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : (int64_t)frame->time_base.den;
}

void mbt_avutil_frame_set_time_base(moonbit_value_t obj, int64_t num,
                                    int64_t den) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->time_base.num = (int)num;
    frame->time_base.den = (int)den;
  }
}

int32_t mbt_avutil_frame_key_frame(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame == NULL) {
    return 0;
  }
#if LIBAVUTIL_VERSION_MAJOR >= 59
  return (frame->flags & AV_FRAME_FLAG_KEY) != 0 ? 1 : 0;
#else
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wdeprecated-declarations"
  int kf = frame->key_frame;
#pragma GCC diagnostic pop
  return (kf || (frame->flags & AV_FRAME_FLAG_KEY)) ? 1 : 0;
#endif
}

void mbt_avutil_frame_set_key_frame(moonbit_value_t obj, int32_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame == NULL) {
    return;
  }
  if (v) {
    frame->flags |= AV_FRAME_FLAG_KEY;
  } else {
    frame->flags &= ~AV_FRAME_FLAG_KEY;
  }
#if LIBAVUTIL_VERSION_MAJOR < 59
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wdeprecated-declarations"
  frame->key_frame = v ? 1 : 0;
#pragma GCC diagnostic pop
#endif
}

int32_t mbt_avutil_frame_pict_type(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : (int32_t)frame->pict_type;
}

void mbt_avutil_frame_set_pict_type(moonbit_value_t obj, int32_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->pict_type = (enum AVPictureType)v;
  }
}

int32_t mbt_avutil_frame_color_range(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : (int32_t)frame->color_range;
}

void mbt_avutil_frame_set_color_range(moonbit_value_t obj, int32_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->color_range = (enum AVColorRange)v;
  }
}

int32_t mbt_avutil_frame_color_primaries(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : (int32_t)frame->color_primaries;
}

void mbt_avutil_frame_set_color_primaries(moonbit_value_t obj, int32_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->color_primaries = (enum AVColorPrimaries)v;
  }
}

int32_t mbt_avutil_frame_color_trc(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : (int32_t)frame->color_trc;
}

void mbt_avutil_frame_set_color_trc(moonbit_value_t obj, int32_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->color_trc = (enum AVColorTransferCharacteristic)v;
  }
}

int32_t mbt_avutil_frame_colorspace(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : (int32_t)frame->colorspace;
}

void mbt_avutil_frame_set_colorspace(moonbit_value_t obj, int32_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame != NULL) {
    frame->colorspace = (enum AVColorSpace)v;
  }
}

int32_t mbt_avutil_frame_channels(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  return frame == NULL ? 0 : frame->ch_layout.nb_channels;
}

void mbt_avutil_frame_set_channels(moonbit_value_t obj, int32_t v) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame == NULL) {
    return;
  }
  av_channel_layout_uninit(&frame->ch_layout);
  if (v > 0) {
    av_channel_layout_default(&frame->ch_layout, v);
  }
}

moonbit_bytes_t mbt_avutil_frame_ch_layout_describe(moonbit_value_t obj) {
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
  if (frame == NULL || frame->ch_layout.nb_channels == 0) {
    return mbt_ffmpeg_copy_cstring("");
  }
  char buf[256];
  int n = av_channel_layout_describe(&frame->ch_layout, buf, sizeof(buf));
  if (n < 0) {
    return mbt_ffmpeg_copy_cstring("");
  }
  return mbt_ffmpeg_copy_cstring(buf);
}

void *mbt_avutil_frame_clone(moonbit_value_t obj) {
  AVFrame *src = mbt_avutil_unwrap_frame(obj);
  if (src == NULL) {
    return NULL;
  }
  /* av_frame_clone/av_frame_ref require allocated buffers; empty
   * frames (no buf[0]) fail with EINVAL. Fall back to alloc+props. */
  if (src->buf[0] != NULL) {
    return (void *)av_frame_clone(src);
  }
  AVFrame *dst = av_frame_alloc();
  if (dst == NULL) {
    return NULL;
  }
  if (av_frame_copy_props(dst, src) < 0) {
    av_frame_free(&dst);
    return NULL;
  }
  dst->format = src->format;
  dst->width = src->width;
  dst->height = src->height;
  dst->nb_samples = src->nb_samples;
  dst->sample_rate = src->sample_rate;
  if (src->ch_layout.nb_channels > 0) {
    if (av_channel_layout_copy(&dst->ch_layout, &src->ch_layout) < 0) {
      av_frame_free(&dst);
      return NULL;
    }
  }
  return (void *)dst;
}

int32_t mbt_avutil_frame_copy_props(moonbit_value_t dst, moonbit_value_t src) {
  AVFrame *d = mbt_avutil_unwrap_frame(dst);
  AVFrame *s = mbt_avutil_unwrap_frame(src);
  if (d == NULL || s == NULL) {
    return AVERROR(EINVAL);
  }
  return av_frame_copy_props(d, s);
}

/* ------------------------------------------------------------------ */
/* Dictionary extras                                                   */
/* ------------------------------------------------------------------ */

int32_t mbt_avutil_dict_remove(moonbit_value_t obj, moonbit_bytes_t key) {
  mbt_avutil_dict_t *h = (mbt_avutil_dict_t *)obj;
  if (h == NULL) {
    return AVERROR(EINVAL);
  }
  char kstack[256];
  int kheap = 0;
  int32_t errnum = 0;
  char *k = mbt_ffmpeg_path_to_cstr(key, kstack, sizeof(kstack), &kheap,
                                    &errnum);
  if (k == NULL) {
    return errnum;
  }
  int32_t ret = av_dict_set(&h->dict, k, NULL, 0);
  mbt_ffmpeg_free_cstr(k, kheap);
  return ret;
}

static const AVDictionaryEntry *mbt_avutil_dict_nth(AVDictionary *dict,
                                                    int32_t index) {
  const AVDictionaryEntry *e = NULL;
  int32_t i = 0;
  while ((e = av_dict_iterate(dict, e)) != NULL) {
    if (i == index) {
      return e;
    }
    i++;
  }
  return NULL;
}

moonbit_bytes_t mbt_avutil_dict_key_at(moonbit_value_t obj, int32_t index) {
  const AVDictionaryEntry *e =
      mbt_avutil_dict_nth(mbt_avutil_unwrap_dict(obj), index);
  return mbt_ffmpeg_copy_cstring(e != NULL ? e->key : "");
}

moonbit_bytes_t mbt_avutil_dict_value_at(moonbit_value_t obj, int32_t index) {
  const AVDictionaryEntry *e =
      mbt_avutil_dict_nth(mbt_avutil_unwrap_dict(obj), index);
  return mbt_ffmpeg_copy_cstring(e != NULL ? e->value : "");
}

/* ------------------------------------------------------------------ */
/* Log                                                                 */
/* ------------------------------------------------------------------ */

int32_t mbt_avutil_log_get_level(void) { return av_log_get_level(); }

void mbt_avutil_log_set_level(int32_t level) { av_log_set_level(level); }

/* ------------------------------------------------------------------ */
/* AudioFifo                                                           */
/* ------------------------------------------------------------------ */

typedef struct {
  AVAudioFifo *fifo;
  enum AVSampleFormat fmt;
  int32_t channels;
  int32_t last_err;
} mbt_avutil_fifo_t;

static void mbt_avutil_fifo_finalize(void *p) {
  mbt_avutil_fifo_t *h = (mbt_avutil_fifo_t *)p;
  if (h != NULL && h->fifo != NULL) {
    av_audio_fifo_free(h->fifo);
    h->fifo = NULL;
  }
}

static mbt_avutil_fifo_t *mbt_avutil_unwrap_fifo(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  return (mbt_avutil_fifo_t *)obj;
}

moonbit_value_t mbt_avutil_fifo_new(int32_t sample_fmt, int32_t channels,
                                    int32_t nb_samples) {
  mbt_avutil_fifo_t *h = (mbt_avutil_fifo_t *)moonbit_make_external_object(
      mbt_avutil_fifo_finalize, sizeof(mbt_avutil_fifo_t));
  h->fifo = NULL;
  h->fmt = (enum AVSampleFormat)sample_fmt;
  h->channels = channels;
  if (channels > 0 && nb_samples >= 0) {
    h->fifo = av_audio_fifo_alloc((enum AVSampleFormat)sample_fmt, channels,
                                  nb_samples > 0 ? nb_samples : 1);
  }
  return (moonbit_value_t)h;
}

int32_t mbt_avutil_fifo_is_null(moonbit_value_t obj) {
  mbt_avutil_fifo_t *h = mbt_avutil_unwrap_fifo(obj);
  return (h == NULL || h->fifo == NULL) ? 1 : 0;
}

void mbt_avutil_fifo_close(moonbit_value_t obj) {
  mbt_avutil_fifo_t *h = mbt_avutil_unwrap_fifo(obj);
  if (h != NULL && h->fifo != NULL) {
    av_audio_fifo_free(h->fifo);
    h->fifo = NULL;
  }
}

int32_t mbt_avutil_fifo_size(moonbit_value_t obj) {
  mbt_avutil_fifo_t *h = mbt_avutil_unwrap_fifo(obj);
  return (h != NULL && h->fifo != NULL) ? av_audio_fifo_size(h->fifo) : 0;
}

int32_t mbt_avutil_fifo_space(moonbit_value_t obj) {
  mbt_avutil_fifo_t *h = mbt_avutil_unwrap_fifo(obj);
  return (h != NULL && h->fifo != NULL) ? av_audio_fifo_space(h->fifo) : 0;
}

int32_t mbt_avutil_fifo_realloc(moonbit_value_t obj, int32_t nb_samples) {
  mbt_avutil_fifo_t *h = mbt_avutil_unwrap_fifo(obj);
  if (h == NULL || h->fifo == NULL) {
    return AVERROR(EINVAL);
  }
  return av_audio_fifo_realloc(h->fifo, nb_samples);
}

int32_t mbt_avutil_fifo_write_bytes(moonbit_value_t obj, moonbit_bytes_t src,
                                    int32_t nb_samples) {
  mbt_avutil_fifo_t *h = mbt_avutil_unwrap_fifo(obj);
  if (h == NULL || h->fifo == NULL || nb_samples < 0) {
    return AVERROR(EINVAL);
  }
  if (nb_samples == 0) {
    return 0;
  }
  int need = av_samples_get_buffer_size(NULL, h->channels, nb_samples, h->fmt,
                                        1);
  if (need < 0) {
    return need;
  }
  if (mbt_ffmpeg_bytes_len(src) < (size_t)need) {
    return AVERROR(EINVAL);
  }
  uint8_t *data[AV_NUM_DATA_POINTERS];
  memset(data, 0, sizeof(data));
  int linesize = 0;
  int ret = av_samples_fill_arrays(
      data, &linesize, (uint8_t *)mbt_ffmpeg_bytes_ptr(src), h->channels,
      nb_samples, h->fmt, 1);
  if (ret < 0) {
    return ret;
  }
  return av_audio_fifo_write(h->fifo, (void **)data, nb_samples);
}

static moonbit_bytes_t mbt_avutil_fifo_copy_samples(mbt_avutil_fifo_t *h,
                                                    int32_t nb_samples,
                                                    int peek) {
  if (h != NULL) {
    h->last_err = 0;
  }
  if (h == NULL || h->fifo == NULL || nb_samples < 0) {
    if (h != NULL) {
      h->last_err = AVERROR(EINVAL);
    }
    return moonbit_make_bytes_raw(0);
  }
  int have = av_audio_fifo_size(h->fifo);
  int n = nb_samples < have ? nb_samples : have;
  if (n <= 0) {
    return moonbit_make_bytes_raw(0);
  }
  int need = av_samples_get_buffer_size(NULL, h->channels, n, h->fmt, 1);
  if (need < 0) {
    h->last_err = need;
    return moonbit_make_bytes_raw(0);
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw(need);
  if (out == NULL) {
    h->last_err = AVERROR(ENOMEM);
    return moonbit_make_bytes_raw(0);
  }
  if (need > 0) {
    memset(out, 0, (size_t)need);
  }
  uint8_t *data[AV_NUM_DATA_POINTERS];
  memset(data, 0, sizeof(data));
  int linesize = 0;
  int ret = av_samples_fill_arrays(data, &linesize, (uint8_t *)out, h->channels,
                                   n, h->fmt, 1);
  if (ret < 0) {
    h->last_err = ret;
    return moonbit_make_bytes_raw(0);
  }
  if (peek) {
    ret = av_audio_fifo_peek(h->fifo, (void **)data, n);
  } else {
    ret = av_audio_fifo_read(h->fifo, (void **)data, n);
  }
  if (ret < 0) {
    h->last_err = ret;
    return moonbit_make_bytes_raw(0);
  }
  return out;
}

moonbit_bytes_t mbt_avutil_fifo_read_bytes(moonbit_value_t obj,
                                           int32_t nb_samples) {
  return mbt_avutil_fifo_copy_samples(mbt_avutil_unwrap_fifo(obj), nb_samples,
                                      0);
}

moonbit_bytes_t mbt_avutil_fifo_peek_bytes(moonbit_value_t obj,
                                           int32_t nb_samples) {
  return mbt_avutil_fifo_copy_samples(mbt_avutil_unwrap_fifo(obj), nb_samples,
                                      1);
}

int32_t mbt_avutil_fifo_last_err(moonbit_value_t obj) {
  mbt_avutil_fifo_t *h = mbt_avutil_unwrap_fifo(obj);
  return h != NULL ? h->last_err : AVERROR(EINVAL);
}

int32_t mbt_avutil_fifo_drain(moonbit_value_t obj, int32_t nb_samples) {
  mbt_avutil_fifo_t *h = mbt_avutil_unwrap_fifo(obj);
  if (h == NULL || h->fifo == NULL) {
    return AVERROR(EINVAL);
  }
  return av_audio_fifo_drain(h->fifo, nb_samples);
}

void mbt_avutil_fifo_reset(moonbit_value_t obj) {
  mbt_avutil_fifo_t *h = mbt_avutil_unwrap_fifo(obj);
  if (h != NULL && h->fifo != NULL) {
    av_audio_fifo_reset(h->fifo);
  }
}

/* ------------------------------------------------------------------ */
/* HwDeviceContext handle: owning AVBufferRef* (AVHWDeviceContext)     */
/* ------------------------------------------------------------------ */

typedef struct {
  AVBufferRef *ref;
} mbt_hwdevice_t;

static void mbt_hwdevice_finalize(void *p) {
  mbt_hwdevice_t *h = (mbt_hwdevice_t *)p;
  if (h != NULL && h->ref != NULL) {
    av_buffer_unref(&h->ref);
    h->ref = NULL;
  }
}

static moonbit_value_t mbt_wrap_hwdevice(AVBufferRef *ref) {
  mbt_hwdevice_t *h = (mbt_hwdevice_t *)moonbit_make_external_object(
      mbt_hwdevice_finalize, sizeof(mbt_hwdevice_t));
  h->ref = ref;
  return (moonbit_value_t)h;
}

int32_t mbt_avutil_hwdevice_find_type_by_name(moonbit_bytes_t name) {
  char stack_buf[64];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *n = mbt_ffmpeg_path_to_cstr(name, stack_buf, sizeof(stack_buf),
                                    &heap_flag, &errnum);
  int32_t type;
  if (n == NULL) {
    return (int32_t)AV_HWDEVICE_TYPE_NONE;
  }
  type = (int32_t)av_hwdevice_find_type_by_name(n);
  mbt_ffmpeg_free_cstr(n, heap_flag);
  return type;
}

moonbit_bytes_t mbt_avutil_hwdevice_get_type_name(int32_t type) {
  const char *name =
      av_hwdevice_get_type_name((enum AVHWDeviceType)type);
  return mbt_ffmpeg_copy_cstring(name == NULL ? "" : name);
}

int32_t mbt_avutil_hwdevice_iterate_types(int32_t prev) {
  return (int32_t)av_hwdevice_iterate_types((enum AVHWDeviceType)prev);
}

int32_t mbt_avutil_hwdevice_none(void) {
  return (int32_t)AV_HWDEVICE_TYPE_NONE;
}

void *mbt_avutil_hwdevice_create(int32_t type, moonbit_bytes_t device,
                                 void *errbuf) {
  char stack_buf[256];
  int heap_flag = 0;
  int32_t errnum = 0;
  char *dev = NULL;
  const char *dev_arg = NULL;
  AVBufferRef *ref = NULL;
  int rc;
  if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
    ((int32_t *)errbuf)[0] = 0;
  }
  if (type <= 0) {
    if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
      ((int32_t *)errbuf)[0] = AVERROR(EINVAL);
    }
    return NULL;
  }
  if (mbt_ffmpeg_bytes_len(device) > 0) {
    dev = mbt_ffmpeg_path_to_cstr(device, stack_buf, sizeof(stack_buf),
                                  &heap_flag, &errnum);
    if (dev == NULL) {
      if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
        ((int32_t *)errbuf)[0] = errnum == 0 ? AVERROR(EINVAL) : errnum;
      }
      return NULL;
    }
    if (dev[0] != '\0') {
      dev_arg = dev;
    }
  }
  rc = av_hwdevice_ctx_create(&ref, (enum AVHWDeviceType)type, dev_arg, NULL,
                              0);
  mbt_ffmpeg_free_cstr(dev, heap_flag);
  if (rc < 0) {
    if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
      ((int32_t *)errbuf)[0] = rc;
    }
    return NULL;
  }
  return mbt_wrap_hwdevice(ref);
}

int32_t mbt_ffmpeg_hwdevice_is_null(void *p) { return p == NULL ? 1 : 0; }

moonbit_value_t mbt_ffmpeg_assume_hwdevice(void *p) {
  return (moonbit_value_t)p;
}

void mbt_avutil_hwdevice_close(moonbit_value_t obj) {
  mbt_hwdevice_t *h = (mbt_hwdevice_t *)obj;
  if (h != NULL && h->ref != NULL) {
    av_buffer_unref(&h->ref);
    h->ref = NULL;
  }
}

/* Cross-package HwDeviceContext unwrap contract (consumed by AvCodec/glue.c). */
void *mbt_avutil_hwdevice_ref(moonbit_value_t obj) {
  mbt_hwdevice_t *h = (mbt_hwdevice_t *)obj;
  return h == NULL ? NULL : h->ref;
}

/* ------------------------------------------------------------------ */
/* HwFramesContext handle: owning AVBufferRef* (AVHWFramesContext)     */
/* ------------------------------------------------------------------ */

typedef struct {
  AVBufferRef *ref;
} mbt_hwframes_t;

static void mbt_hwframes_finalize(void *p) {
  mbt_hwframes_t *h = (mbt_hwframes_t *)p;
  if (h != NULL && h->ref != NULL) {
    av_buffer_unref(&h->ref);
    h->ref = NULL;
  }
}

moonbit_value_t mbt_avutil_wrap_hwframes(void *raw_ref) {
  AVBufferRef *ref = (AVBufferRef *)raw_ref;
  if (ref == NULL) {
    return NULL;
  }
  mbt_hwframes_t *h = (mbt_hwframes_t *)moonbit_make_external_object(
      mbt_hwframes_finalize, sizeof(mbt_hwframes_t));
  h->ref = ref;
  return (moonbit_value_t)h;
}

void *mbt_avutil_hwframes_ref(moonbit_value_t obj) {
  mbt_hwframes_t *h = (mbt_hwframes_t *)obj;
  return h == NULL ? NULL : h->ref;
}

static AVHWFramesContext *mbt_unwrap_hwframes_ctx(moonbit_value_t obj) {
  mbt_hwframes_t *h = (mbt_hwframes_t *)obj;
  if (h == NULL || h->ref == NULL || h->ref->data == NULL) {
    return NULL;
  }
  return (AVHWFramesContext *)h->ref->data;
}

void *mbt_avutil_hwframes_create(moonbit_value_t dev_obj, int32_t format,
                                 int32_t sw_format, int32_t width,
                                 int32_t height, int32_t initial_pool_size,
                                 void *errbuf) {
  AVBufferRef *dev_ref = (AVBufferRef *)mbt_avutil_hwdevice_ref(dev_obj);
  AVBufferRef *fref = NULL;
  AVHWFramesContext *fctx = NULL;
  int rc;
  if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
    ((int32_t *)errbuf)[0] = 0;
  }
  if (dev_ref == NULL || format < 0 || sw_format < 0 || width <= 0 ||
      height <= 0 || initial_pool_size < 0) {
    if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
      ((int32_t *)errbuf)[0] = AVERROR(EINVAL);
    }
    return NULL;
  }
  fref = av_hwframe_ctx_alloc(dev_ref);
  if (fref == NULL) {
    if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
      ((int32_t *)errbuf)[0] = AVERROR(ENOMEM);
    }
    return NULL;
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
    if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
      ((int32_t *)errbuf)[0] = rc;
    }
    return NULL;
  }
  return mbt_avutil_wrap_hwframes(fref);
}

int32_t mbt_ffmpeg_hwframes_is_null(void *p) { return p == NULL ? 1 : 0; }

moonbit_value_t mbt_ffmpeg_assume_hwframes(void *p) {
  return (moonbit_value_t)p;
}

int32_t mbt_avutil_hwframes_get_buffer(moonbit_value_t frames_obj,
                                       moonbit_value_t frame_obj) {
  AVBufferRef *fref = (AVBufferRef *)mbt_avutil_hwframes_ref(frames_obj);
  AVFrame *frame = (AVFrame *)mbt_avutil_frame_ptr(frame_obj);
  if (fref == NULL || frame == NULL) {
    return AVERROR(EINVAL);
  }
  return av_hwframe_get_buffer(fref, frame, 0);
}

int32_t mbt_avutil_hwframes_format(moonbit_value_t obj) {
  AVHWFramesContext *fctx = mbt_unwrap_hwframes_ctx(obj);
  return fctx == NULL ? (int32_t)AV_PIX_FMT_NONE : (int32_t)fctx->format;
}

int32_t mbt_avutil_hwframes_sw_format(moonbit_value_t obj) {
  AVHWFramesContext *fctx = mbt_unwrap_hwframes_ctx(obj);
  return fctx == NULL ? (int32_t)AV_PIX_FMT_NONE : (int32_t)fctx->sw_format;
}

int32_t mbt_avutil_hwframes_width(moonbit_value_t obj) {
  AVHWFramesContext *fctx = mbt_unwrap_hwframes_ctx(obj);
  return fctx == NULL ? 0 : fctx->width;
}

int32_t mbt_avutil_hwframes_height(moonbit_value_t obj) {
  AVHWFramesContext *fctx = mbt_unwrap_hwframes_ctx(obj);
  return fctx == NULL ? 0 : fctx->height;
}

void mbt_avutil_hwframes_close(moonbit_value_t obj) {
  mbt_hwframes_t *h = (mbt_hwframes_t *)obj;
  if (h != NULL && h->ref != NULL) {
    av_buffer_unref(&h->ref);
    h->ref = NULL;
  }
}

int32_t mbt_avutil_frame_hw_transfer_data(moonbit_value_t dst_obj,
                                          moonbit_value_t src_obj,
                                          int32_t flags) {
  AVFrame *dst = (AVFrame *)mbt_avutil_frame_ptr(dst_obj);
  AVFrame *src = (AVFrame *)mbt_avutil_frame_ptr(src_obj);
  if (dst == NULL || src == NULL) {
    return AVERROR(EINVAL);
  }
  return av_hwframe_transfer_data(dst, src, flags);
}

int32_t mbt_avutil_frame_is_hw_frame(moonbit_value_t obj) {
  AVFrame *f = (AVFrame *)mbt_avutil_frame_ptr(obj);
  return (f != NULL && f->hw_frames_ctx != NULL) ? 1 : 0;
}

/* ------------------------------------------------------------------ */
/* Frame side_data (HDR metadata, display matrix, etc.)                */
/* ------------------------------------------------------------------ */

int32_t mbt_avutil_frame_side_data_count(moonbit_value_t obj) {
  AVFrame *f = (AVFrame *)mbt_avutil_frame_ptr(obj);
  return f == NULL ? 0 : f->nb_side_data;
}

int32_t mbt_avutil_frame_side_data_type_at(moonbit_value_t obj, int32_t index) {
  AVFrame *f = (AVFrame *)mbt_avutil_frame_ptr(obj);
  if (f == NULL || index < 0 || index >= f->nb_side_data ||
      f->side_data[index] == NULL) {
    return -1;
  }
  return (int32_t)f->side_data[index]->type;
}

moonbit_bytes_t mbt_avutil_frame_side_data_get(moonbit_value_t obj,
                                               int32_t data_type,
                                               void *foundbuf) {
  AVFrame *f = (AVFrame *)mbt_avutil_frame_ptr(obj);
  AVFrameSideData *sd;
  if (foundbuf != NULL && Moonbit_array_length(foundbuf) > 0) {
    ((int32_t *)foundbuf)[0] = 0;
  }
  if (f == NULL) {
    return moonbit_make_bytes(0, 0);
  }
  sd = av_frame_get_side_data(f, (enum AVFrameSideDataType)data_type);
  if (sd == NULL) {
    return moonbit_make_bytes(0, 0);
  }
  if (foundbuf != NULL && Moonbit_array_length(foundbuf) > 0) {
    ((int32_t *)foundbuf)[0] = 1;
  }
  if (sd->size == 0 || sd->data == NULL) {
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)sd->size);
  memcpy(out, sd->data, sd->size);
  return out;
}

int32_t mbt_avutil_frame_add_side_data(moonbit_value_t obj, int32_t data_type,
                                       moonbit_bytes_t data) {
  AVFrame *f = (AVFrame *)mbt_avutil_frame_ptr(obj);
  size_t len = mbt_ffmpeg_bytes_len(data);
  AVFrameSideData *sd;
  if (f == NULL) {
    return AVERROR(EINVAL);
  }
  av_frame_remove_side_data(f, (enum AVFrameSideDataType)data_type);
  sd = av_frame_new_side_data(f, (enum AVFrameSideDataType)data_type, len);
  if (sd == NULL) {
    return AVERROR(ENOMEM);
  }
  if (len > 0) {
    memcpy(sd->data, mbt_ffmpeg_bytes_ptr(data), len);
  }
  return 0;
}
