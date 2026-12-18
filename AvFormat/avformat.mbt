///|
// port-status: accepted
//
// libavformat (opraying/ffmpeg/AvFormat) — native + js shared constants
// and version helpers. Owning handles and FFI live in avformat_native.mbt
// / avformat_js.mbt so public signatures stay identical across targets.

///|
pub const AVMEDIA_TYPE_UNKNOWN : Int32 = -1

///|
pub const AVMEDIA_TYPE_VIDEO : Int32 = 0

///|
pub const AVMEDIA_TYPE_AUDIO : Int32 = 1

///|
pub const AVMEDIA_TYPE_DATA : Int32 = 2

///|
pub const AVMEDIA_TYPE_SUBTITLE : Int32 = 3

///|
pub const AVMEDIA_TYPE_ATTACHMENT : Int32 = 4

///|
pub const AVMEDIA_TYPE_NB : Int32 = 5

///|
/// `AVSEEK_FLAG_BACKWARD`: seek to any frame before the requested timestamp.
pub const AVSEEK_FLAG_BACKWARD : Int32 = 1

///|
/// `AVSEEK_FLAG_BYTE`: seeking based on position in bytes.
pub const AVSEEK_FLAG_BYTE : Int32 = 2

///|
/// `AVSEEK_FLAG_ANY`: seek to any frame, not just keyframes.
pub const AVSEEK_FLAG_ANY : Int32 = 4

///|
/// `AVSEEK_FLAG_FRAME`: seeking based on frame number.
pub const AVSEEK_FLAG_FRAME : Int32 = 8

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

///|
/// Seek from beginning of stream (SEEK_SET).
pub const AVSEEK_SET : Int32 = 0

///|
/// Seek relative to current position (SEEK_CUR).
pub const AVSEEK_CUR : Int32 = 1

///|
/// Seek relative to end of stream (SEEK_END).
pub const AVSEEK_END : Int32 = 2

///|
/// Query total stream size in AVIO seek callback (AVSEEK_SIZE).
pub const AVSEEK_SIZE : Int32 = 65536

///|
/// Force seek even on unseekable streams (AVSEEK_FORCE).
pub const AVSEEK_FORCE : Int32 = 131072
