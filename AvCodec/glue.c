/*
 * AvCodec glue (day-one slice).
 *
 *  - avcodec_get_name returns a libav-owned string: copy it out.
 *  - avcodec_find_decoder_by_name takes a NUL-terminated UTF-8 name:
 *    convert borrowed MoonBit Bytes via FfmpegRuntime's path helper
 *    (generic C-string conversion) and report only existence — the
 *    borrowed `const AVCodec*` handle API lands with the AVCodecContext
 *    port (see docs/PORTING.md); never free a codec.
 */

#include <stdint.h>
#include <stdlib.h>

#include <libavcodec/avcodec.h>
#include <moonbit.h>

extern moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s);
extern char *mbt_ffmpeg_path_to_cstr(moonbit_bytes_t b, char *stack_buf,
                                     size_t stack_cap, int *heap_flag,
                                     int32_t *errnum);
extern void mbt_ffmpeg_free_cstr(char *p, int heap_flag);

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
