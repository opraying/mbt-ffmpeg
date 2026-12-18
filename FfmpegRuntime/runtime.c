/*
 * FfmpegRuntime: shared C helpers for the libav* bindings.
 *
 * Ownership / ABI rules (see docs/ARCHITECTURE.md):
 *  - MoonBit Bytes parameters are borrowed (#borrow); the C side reads
 *    them via mbt_ffmpeg_bytes_ptr/len and never retains or mutates them.
 *  - C strings returned to MoonBit are always COPIED into a fresh MoonBit
 *    Bytes (mbt_ffmpeg_copy_cstring); libav-owned strings are never freed
 *    by us and never exposed by pointer.
 */

#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <libavutil/error.h>
#include <moonbit.h>

/* ------------------------------------------------------------------ */
/* Canonical AVERROR codes for the linked platform/libavutil headers.  */
/* ------------------------------------------------------------------ */

int32_t mbt_ffmpeg_averror_eof(void) { return AVERROR_EOF; }
int32_t mbt_ffmpeg_averror_eagain(void) { return AVERROR(EAGAIN); }
int32_t mbt_ffmpeg_averror_einval(void) { return AVERROR(EINVAL); }
int32_t mbt_ffmpeg_averror_enomem(void) { return AVERROR(ENOMEM); }
int32_t mbt_ffmpeg_averror_enoent(void) { return AVERROR(ENOENT); }
int32_t mbt_ffmpeg_averror_enosys(void) { return AVERROR(ENOSYS); }
int32_t mbt_ffmpeg_averror_invaliddata(void) { return AVERROR_INVALIDDATA; }
int32_t mbt_ffmpeg_averror_decoder_not_found(void) { return AVERROR_DECODER_NOT_FOUND; }
int32_t mbt_ffmpeg_averror_demuxer_not_found(void) { return AVERROR_DEMUXER_NOT_FOUND; }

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

moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s) {
  size_t n = s == NULL ? 0 : strlen(s);
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)n);
  if (n > 0 && out != NULL) {
    memcpy(out, s, n);
  }
  return out;
}

moonbit_bytes_t mbt_ffmpeg_error_bytes(int32_t errnum) {
  char buf[256];
  buf[0] = '\0';
  av_strerror(errnum, buf, sizeof(buf));
  return mbt_ffmpeg_copy_cstring(buf);
}

char *mbt_ffmpeg_path_to_cstr(moonbit_bytes_t b, char *stack_buf,
                              size_t stack_cap, int *heap_flag,
                              int32_t *errnum) {
  size_t n = mbt_ffmpeg_bytes_len(b);
  const unsigned char *p = (const unsigned char *)mbt_ffmpeg_bytes_ptr(b);
  *heap_flag = 0;
  for (size_t i = 0; i < n; i++) {
    if (p[i] == 0) {
      *errnum = AVERROR(EINVAL);
      return NULL;
    }
  }
  char *out;
  if (n + 1 <= stack_cap) {
    out = stack_buf;
  } else {
    out = (char *)malloc(n + 1);
    if (out == NULL) {
      *errnum = AVERROR(ENOMEM);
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
