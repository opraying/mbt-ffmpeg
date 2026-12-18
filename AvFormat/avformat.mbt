///|
// port-status: accepted
//
// libavformat (opraying/ffmpeg/AvFormat) — native + js shared constants
// and version helpers. Owning handles and FFI live in avformat_native.mbt
// / avformat_js.mbt so public signatures stay identical across targets.

///|
/// Major component of `LIBAVFORMAT_VERSION_INT`.
pub fn version_major() -> UInt32 {
  (avformat_version() >> 16) & 0xFFU
}

///|
/// Minor component of `LIBAVFORMAT_VERSION_INT`.
pub fn version_minor() -> UInt32 {
  (avformat_version() >> 8) & 0xFFU
}

///|
/// Micro component of `LIBAVFORMAT_VERSION_INT`.
pub fn version_micro() -> UInt32 {
  avformat_version() & 0xFFU
}

///|
/// `av_strerror` passthrough (shared via FfmpegRuntime).
pub fn error_message(code : Int32) -> String {
  @FfmpegRuntime.error_message(code)
}

///|
/// rust-ffmpeg `format::context::Input` alias for `FormatContext`.
pub type InputContext = FormatContext

///|
/// rust-ffmpeg `format::context::Output` alias for `FormatOutputContext`.
pub type OutputContext = FormatOutputContext

///|
/// Container chapter entry (AVChapter).
pub(all) struct Chapter {
  id : Int64
  time_base : @AvUtil.Rational
  start : Int64
  end : Int64
  metadata : Array[(String, String)]
}
