/*
 * AvUtil glue: only what cannot be linked directly.
 *
 *  - av_rescale_q is `static inline` in libavutil/rational.h, so there is
 *    no exported symbol to call from MoonBit; the shim forwards to it with
 *    an explicit AVRational{num, den} pair per side.
 *  - avutil_configuration() returns a libav-owned `const char*`; copy it
 *    into fresh MoonBit Bytes via FfmpegRuntime's helper (declared here,
 *    headerless, same convention as mbt-linux/LinuxRuntime).
 */

#include <stdint.h>

#include <libavutil/avutil.h>
#include <moonbit.h>
#include <libavutil/rational.h>

extern moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s);

moonbit_bytes_t mbt_avutil_configuration_bytes(void) {
  return mbt_ffmpeg_copy_cstring(avutil_configuration());
}

int64_t mbt_avutil_rescale_q(int64_t a, int64_t b_num, int64_t b_den,
                             int64_t c_num, int64_t c_den) {
  AVRational b = { b_num, b_den };
  AVRational c = { c_num, c_den };
  return av_rescale_q(a, b, c);
}
