///|
// port-status: accepted
//
// libavutil (opraying/ffmpeg/AvUtil) — foundation layer (native + js).
//
// Shared pure-MoonBit types and constants (Rational, time bases, pixel
// formats, version/error helpers) live here; backend-specific Frame,
// Dictionary, and libavutil C/Wasm calls live in avutil_native.mbt and
// avutil_js.mbt.

///|
/// Major version component of LIBAVUTIL_VERSION_INT.
pub fn version_major() -> UInt32 {
  let v = avutil_version()
  (v >> 16) & 0xFFU
}

///|
/// Minor version component of LIBAVUTIL_VERSION_INT.
pub fn version_minor() -> UInt32 {
  let v = avutil_version()
  (v >> 8) & 0xFFU
}

///|
/// Micro version component of LIBAVUTIL_VERSION_INT.
pub fn version_micro() -> UInt32 {
  let v = avutil_version()
  v & 0xFFU
}

///|
/// configuration() decoded as a MoonBit String.
pub fn configuration_string() -> String {
  @utf8.decode_lossy(configuration())
}

///|
/// AV_TIME_BASE: microsecond time base used by AVFormatContext durations.
pub const AV_TIME_BASE : Int32 = 1_000_000

///|
/// AV_TIME_BASE_Q numerator (1).
pub const AV_TIME_BASE_Q_NUM : Int64 = 1L

///|
/// AV_TIME_BASE_Q denominator (1000000).
pub const AV_TIME_BASE_Q_DEN : Int64 = 1_000_000L

///|
/// error_message passthrough (av_strerror lives in libavutil; the
/// implementation is shared via FfmpegRuntime).
pub fn error_message(code : Int32) -> String {
  @FfmpegRuntime.error_message(code)
}

///|
/// Rescale a microsecond timestamp (AV_TIME_BASE units) into
/// num/den units — the most common av_rescale_q call shape.
pub fn rescale_from_microseconds(ts : Int64, num : Int64, den : Int64) -> Int64 {
  rescale_q(ts, AV_TIME_BASE_Q_NUM, AV_TIME_BASE_Q_DEN, num, den)
}

///|
/// AV_NUM_DATA_POINTERS: number of plane slots in AVFrame.data/linesize.
pub const AV_NUM_DATA_POINTERS : Int32 = 8

///|
/// AV_PIX_FMT_NONE (-1): no pixel format set — the frame default.
pub const PIX_FMT_NONE : Int32 = -1

///|
/// AV_PIX_FMT_YUV420P (0).
pub const PIX_FMT_YUV420P : Int32 = 0

///|
/// AV_PIX_FMT_RGB24 (2): packed RGB, 24bpp.
pub const PIX_FMT_RGB24 : Int32 = 2

///|
/// AV_PIX_FMT_GRAY8 (8).
pub const PIX_FMT_GRAY8 : Int32 = 8

///|
/// AV_PIX_FMT_NV12 (23).
pub const PIX_FMT_NV12 : Int32 = 23

///|
/// A rational number num/den, mirroring libavutil's AVRational.
#derive(Eq, Debug)
pub struct Rational {
  num : Int64
  den : Int64
}

///|
pub extend Rational with Eq::{equal, not_equal}

///|
/// Build a Rational from numerator/denominator (not normalized).
pub fn Rational::new(num : Int64, den : Int64) -> Rational {
  { num, den, }
}

///|
/// AV_TIME_BASE_Q as a Rational (1/1000000).
pub fn time_base_q() -> Rational {
  { num: AV_TIME_BASE_Q_NUM, den: AV_TIME_BASE_Q_DEN, }
}

///|
/// Whether this rational is a usable libav time base (den != 0).
pub fn Rational::is_valid(self : Rational) -> Bool {
  self.den != 0L
}

///|
/// av_rescale_q(a, self, other): rescale a from this time base to
/// other's time base.
pub fn Rational::rescale(self : Rational, a : Int64, other : Rational) -> Int64 {
  rescale_q(a, self.num, self.den, other.num, other.den)
}

///|
/// Rescale a from time base b to time base c — struct-shaped
/// sibling of rescale_q.
pub fn rescale_q_rational(a : Int64, b : Rational, c : Rational) -> Int64 {
  b.rescale(a, c)
}
