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

#include <libavutil/avutil.h>
#include <libavutil/dict.h>
#include <libavutil/frame.h>
#include <libavutil/pixfmt.h>
#include <libavutil/rational.h>
#include <moonbit.h>

typedef void *moonbit_value_t;

extern moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s);
extern char *mbt_ffmpeg_path_to_cstr(moonbit_bytes_t b, char *stack_buf,
                                     size_t stack_cap, int *heap_flag,
                                     int32_t *errnum);
extern void mbt_ffmpeg_free_cstr(char *p, int heap_flag);

moonbit_bytes_t mbt_avutil_configuration_bytes(void) {
  return mbt_ffmpeg_copy_cstring(avutil_configuration());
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
                                             int32_t length, int32_t *ok_out) {
  ok_out[0] = 0;
  AVFrame *frame = mbt_avutil_unwrap_frame(obj);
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
  ok_out[0] = 1;
  return out;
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
