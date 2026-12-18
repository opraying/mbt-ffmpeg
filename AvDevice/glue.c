/*
 * AvDevice glue (port-status: accepted) — version/config/license +
 * device-format enumeration.
 *
 * No owning handles: `AVInputFormat*` / `AVOutputFormat*` are
 * process-static and are copied out as (name, long_name, flags) triples.
 * Enumeration walks `av_{input,output}_{audio,video}_device_next` by
 * index so MoonBit never sees a raw pointer.
 *
 * FFmpeg 6.1–9.x compatibility:
 *  - `avdevice_register_all` (no-op on 4.0+; still the documented init).
 *  - `av_input_*_device_next` / `av_output_*_device_next` take `const`
 *    format pointers (FFmpeg 5.0+). Never the removed `av_register_*`
 *    APIs.
 */

#include <stdint.h>
#include <string.h>

#include <libavdevice/avdevice.h>
#include <libavformat/avformat.h>
#include <moonbit.h>

extern moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s);

enum {
  MBT_AVDEVICE_IN_AUDIO = 0,
  MBT_AVDEVICE_IN_VIDEO = 1,
  MBT_AVDEVICE_OUT_AUDIO = 2,
  MBT_AVDEVICE_OUT_VIDEO = 3
};

static void mbt_avdevice_ensure(void) { avdevice_register_all(); }

static int32_t *mbt_meta_slot(void *metabuf) {
  if (metabuf != NULL && Moonbit_array_length(metabuf) > 0) {
    return (int32_t *)metabuf;
  }
  return NULL;
}

static void mbt_set_meta(void *metabuf, int32_t found, int32_t flags) {
  int32_t *meta = mbt_meta_slot(metabuf);
  if (meta == NULL) {
    return;
  }
  meta[0] = found;
  if (Moonbit_array_length(metabuf) > 1) {
    meta[1] = flags;
  }
}

static const AVInputFormat *mbt_input_nth(int32_t kind, int32_t index) {
  if (index < 0 ||
      (kind != MBT_AVDEVICE_IN_AUDIO && kind != MBT_AVDEVICE_IN_VIDEO)) {
    return NULL;
  }
  const AVInputFormat *(*nextfn)(const AVInputFormat *) =
      kind == MBT_AVDEVICE_IN_AUDIO ? av_input_audio_device_next
                                    : av_input_video_device_next;
  const AVInputFormat *fmt = NULL;
  int32_t i = 0;
  while ((fmt = nextfn(fmt)) != NULL) {
    if (i == index) {
      return fmt;
    }
    i++;
  }
  return NULL;
}

static const AVOutputFormat *mbt_output_nth(int32_t kind, int32_t index) {
  if (index < 0 ||
      (kind != MBT_AVDEVICE_OUT_AUDIO && kind != MBT_AVDEVICE_OUT_VIDEO)) {
    return NULL;
  }
  const AVOutputFormat *(*nextfn)(const AVOutputFormat *) =
      kind == MBT_AVDEVICE_OUT_AUDIO ? av_output_audio_device_next
                                     : av_output_video_device_next;
  const AVOutputFormat *fmt = NULL;
  int32_t i = 0;
  while ((fmt = nextfn(fmt)) != NULL) {
    if (i == index) {
      return fmt;
    }
    i++;
  }
  return NULL;
}

/* ------------------------------------------------------------------ */
/* Version / configuration / license                                   */
/* ------------------------------------------------------------------ */

moonbit_bytes_t mbt_avdevice_configuration_bytes(void) {
  return mbt_ffmpeg_copy_cstring(avdevice_configuration());
}

moonbit_bytes_t mbt_avdevice_license_bytes(void) {
  return mbt_ffmpeg_copy_cstring(avdevice_license());
}

void mbt_avdevice_register_all(void) { avdevice_register_all(); }

/*
 * Lookup the `index`-th device format of `kind`.
 * metabuf[0] = found (1/0), metabuf[1] = AVFMT_* flags.
 * Returns name bytes (empty when not found).
 */
moonbit_bytes_t mbt_avdevice_name_at(int32_t kind, int32_t index,
                                     void *metabuf) {
  mbt_avdevice_ensure();
  if (kind == MBT_AVDEVICE_IN_AUDIO || kind == MBT_AVDEVICE_IN_VIDEO) {
    const AVInputFormat *fmt = mbt_input_nth(kind, index);
    if (fmt == NULL) {
      mbt_set_meta(metabuf, 0, 0);
      return mbt_ffmpeg_copy_cstring("");
    }
    mbt_set_meta(metabuf, 1, fmt->flags);
    return mbt_ffmpeg_copy_cstring(fmt->name);
  }
  if (kind == MBT_AVDEVICE_OUT_AUDIO || kind == MBT_AVDEVICE_OUT_VIDEO) {
    const AVOutputFormat *fmt = mbt_output_nth(kind, index);
    if (fmt == NULL) {
      mbt_set_meta(metabuf, 0, 0);
      return mbt_ffmpeg_copy_cstring("");
    }
    mbt_set_meta(metabuf, 1, fmt->flags);
    return mbt_ffmpeg_copy_cstring(fmt->name);
  }
  mbt_set_meta(metabuf, 0, 0);
  return mbt_ffmpeg_copy_cstring("");
}

moonbit_bytes_t mbt_avdevice_long_name_at(int32_t kind, int32_t index) {
  mbt_avdevice_ensure();
  if (kind == MBT_AVDEVICE_IN_AUDIO || kind == MBT_AVDEVICE_IN_VIDEO) {
    const AVInputFormat *fmt = mbt_input_nth(kind, index);
    if (fmt == NULL) {
      return mbt_ffmpeg_copy_cstring("");
    }
    return mbt_ffmpeg_copy_cstring(fmt->long_name);
  }
  if (kind == MBT_AVDEVICE_OUT_AUDIO || kind == MBT_AVDEVICE_OUT_VIDEO) {
    const AVOutputFormat *fmt = mbt_output_nth(kind, index);
    if (fmt == NULL) {
      return mbt_ffmpeg_copy_cstring("");
    }
    return mbt_ffmpeg_copy_cstring(fmt->long_name);
  }
  return mbt_ffmpeg_copy_cstring("");
}
