///|
// port-status: smoke
//
// libavcodec (opraying/ffmpeg/AvCodec) — native + js shared surface.

///|
pub fn version_major() -> UInt32 {
  (avcodec_version() >> 16) & 0xFFU
}

///|
pub fn version_minor() -> UInt32 {
  (avcodec_version() >> 8) & 0xFFU
}

///|
pub fn version_micro() -> UInt32 {
  avcodec_version() & 0xFFU
}

///|
pub fn error_message(code : Int32) -> String {
  @FfmpegRuntime.error_message(code)
}

///|
pub const AV_CODEC_ID_NONE : Int32 = 0

///|
pub const AV_CODEC_ID_AAC : Int32 = 86018

///|
pub const AV_CODEC_ID_PCM_S16LE : Int32 = 65536

///|
/// Outcome of one avcodec_receive_frame attempt. Eagain and Eof are
/// VALUES, not errors; real decode failures raise FFmpegError.
pub(all) enum ReceiveOutcome {
  Frame(@AvUtil.Frame)
  Eagain
  Eof
}
