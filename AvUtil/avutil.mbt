///|
// port-status: smoke
//
// libavutil (`opraying/ffmpeg/AvUtil`) — foundation layer.
//
// Day-one slice: version/configuration queries, the `av_rescale_q` inline
// shim, and core constants. The full generated facade (AVFrame, AVBuffer,
// AVDictionary, image utilities, ...) lands per-package in
// docs/PORTING.md order; see docs/ARCHITECTURE.md for the ownership model.

///|
/// `LIBAVUTIL_VERSION_INT` of the linked libavutil.
extern "C" fn avutil_version() -> UInt32 = "avutil_version"

///|
/// `avutil_configuration()` (libav-owned string, copied out in C).
extern "C" fn mbt_avutil_configuration_bytes() -> Bytes = "mbt_avutil_configuration_bytes"

///|
/// `av_rescale_q(a, {b_num,b_den}, {c_num,c_den})`; `av_rescale_q` is a
/// `static inline` in rational.h, hence the glue shim.
extern "C" fn mbt_avutil_rescale_q(
  a : Int64,
  b_num : Int64,
  b_den : Int64,
  c_num : Int64,
  c_den : Int64,
) -> Int64 = "mbt_avutil_rescale_q"

///|
/// Major version component of `LIBAVUTIL_VERSION_INT`.
pub fn version_major() -> UInt32 {
  let v = avutil_version()
  (v >> 16) & 0xFFU
}

///|
/// Minor version component of `LIBAVUTIL_VERSION_INT`.
pub fn version_minor() -> UInt32 {
  let v = avutil_version()
  (v >> 8) & 0xFFU
}

///|
/// Micro version component of `LIBAVUTIL_VERSION_INT`.
pub fn version_micro() -> UInt32 {
  let v = avutil_version()
  v & 0xFFU
}

///|
/// The `--prefix`/configure string FFmpeg was built with, as UTF-8 bytes
/// (decode with `@utf8.decode_lossy` or use `configuration_string`).
pub fn configuration() -> Bytes {
  mbt_avutil_configuration_bytes()
}

///|
/// `configuration()` decoded as a MoonBit `String`.
pub fn configuration_string() -> String {
  @utf8.decode_lossy(configuration())
}

///|
/// Rescale `a` from a `b_num/b_den` time base to a `c_num/c_den` time
/// base (thin wrapper over the `av_rescale_q` inline).
pub fn rescale_q(
  a : Int64,
  b_num : Int64,
  b_den : Int64,
  c_num : Int64,
  c_den : Int64,
) -> Int64 {
  mbt_avutil_rescale_q(a, b_num, b_den, c_num, c_den)
}

///|
/// `AV_TIME_BASE`: microsecond time base used by AVFormatContext durations.
pub const AV_TIME_BASE : Int32 = 1_000_000

///|
/// `AV_TIME_BASE_Q` numerator (1).
pub const AV_TIME_BASE_Q_NUM : Int64 = 1L

///|
/// `AV_TIME_BASE_Q` denominator (1000000).
pub const AV_TIME_BASE_Q_DEN : Int64 = 1_000_000L

///|
/// Rescale a microsecond timestamp (`AV_TIME_BASE` units) into
/// `num/den` units — the most common `av_rescale_q` call shape.

///|
/// `error_message` passthrough (av_strerror lives in libavutil; the
/// implementation is shared via FfmpegRuntime).
pub fn error_message(code : Int32) -> String {
  @FfmpegRuntime.error_message(code)
}

///|
pub fn rescale_from_microseconds(ts : Int64, num : Int64, den : Int64) -> Int64 {
  rescale_q(ts, AV_TIME_BASE_Q_NUM, AV_TIME_BASE_Q_DEN, num, den)
}
