/*
 * FfmpegRuntime: shared C helpers for the libav* bindings.
 *
 * Ownership / ABI rules (see docs/ARCHITECTURE.md):
 *  - MoonBit `Bytes` parameters are borrowed (#borrow); the C side reads
 *    them via mbt_ffmpeg_bytes_ptr/len and never retains or mutates them.
 *  - C strings returned to MoonBit are always COPIED into a fresh MoonBit
 *    `Bytes` (mbt_ffmpeg_copy_cstring); libav-owned strings are never freed
 *    by us and never exposed by pointer.
 *  - `String` (UTF-16 on native) is deliberately NOT converted here on day
 *    one: public byte-oriented APIs take UTF-8 `Bytes`; overlays convert
 *    with `String.to_bytes()` / utf8 decode in pure MoonBit.
 */

#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <libavutil/error.h>
#include <moonbit.h>

/* ------------------------------------------------------------------ */
/* Bytes accessors (borrowed; data pointer is the bytes payload).      */
/* ------------------------------------------------------------------ */

const void *mbt_ffmpeg_bytes_ptr(moonbit_bytes_t b) {
  return (const void *)b;
}

size_t mbt_ffmpeg_bytes_len(moonbit_bytes_t b) {
  if (b == NULL) {
    return 0;
  }
  return (size_t)Moonbit_array_length(b);
}

/*
 * Copy a NUL-terminated UTF-8 C string (or NULL) into a fresh MoonBit
 * Bytes. The result is a normal GC Byte array (no trailing NUL added).
 */
moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s) {
  size_t n = s == NULL ? 0 : strlen(s);
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)n);
  if (n > 0 && out != NULL) {
    memcpy(out, s, n);
  }
  return out;
}

/*
 * av_strerror(errnum) copied into fresh Bytes. av_strerror writes into a
 * caller buffer, so use a stack buffer and copy out immediately — no
 * static/thread-local state survives the call.
 */
moonbit_bytes_t mbt_ffmpeg_error_bytes(int32_t errnum) {
  char buf[256];
  buf[0] = '\0';
  av_strerror(errnum, buf, sizeof(buf));
  return mbt_ffmpeg_copy_cstring(buf);
}

/*
 * Copy borrowed MoonBit UTF-8 bytes into a NUL-terminated C buffer.
 * stack_buf is used when it fits (cap includes the NUL); otherwise a
 * malloc'd buffer is returned and *heap_flag is set to 1 (caller frees).
 * Returns NULL and sets *errnum to AVERROR(EINVAL) if the input contains
 * an interior NUL byte (a path with an interior NUL cannot be a C string).
 */
char *mbt_ffmpeg_path_to_cstr(moonbit_bytes_t b, char *stack_buf,
                              size_t stack_cap, int *heap_flag,
                              int32_t *errnum) {
  size_t n = mbt_ffmpeg_bytes_len(b);
  const unsigned char *p = (const unsigned char *)mbt_ffmpeg_bytes_ptr(b);
  *heap_flag = 0;
  for (size_t i = 0; i < n; i++) {
    if (p[i] == 0) {
      *errnum = -22; /* AVERROR(EINVAL) on POSIX */
      return NULL;
    }
  }
  char *out;
  if (n + 1 <= stack_cap) {
    out = stack_buf;
  } else {
    out = (char *)malloc(n + 1);
    if (out == NULL) {
      *errnum = -12; /* AVERROR(ENOMEM) */
      return NULL;
    }
    *heap_flag = 1;
  }
  if (n > 0) {
    memcpy(out, p, n);
  }
  out[n] = '\0';
  return out;
}

void mbt_ffmpeg_free_cstr(char *p, int heap_flag) {
  if (heap_flag && p != NULL) {
    free(p);
  }
}
