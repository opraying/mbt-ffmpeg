///|
// port-status: accepted
//
// libavcodec (opraying/ffmpeg/AvCodec) — native + js shared surface.
// Decoder + encoder overlays, CodecParameters, Packet ergonomics.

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
pub const AV_CODEC_ID_MPEG4 : Int32 = 12

///|
pub const AV_CODEC_ID_RAWVIDEO : Int32 = 13

///|
pub const AV_CODEC_ID_H264 : Int32 = 27

///|
pub const AV_CODEC_ID_AAC : Int32 = 86018

///|
pub const AV_CODEC_ID_PCM_S16LE : Int32 = 65536

///|
/// `AVMEDIA_TYPE_UNKNOWN`.
pub const AVMEDIA_TYPE_UNKNOWN : Int32 = -1

///|
/// `AVMEDIA_TYPE_VIDEO`.
pub const AVMEDIA_TYPE_VIDEO : Int32 = 0

///|
/// `AVMEDIA_TYPE_AUDIO`.
pub const AVMEDIA_TYPE_AUDIO : Int32 = 1

///|
/// `AVMEDIA_TYPE_DATA`.
pub const AVMEDIA_TYPE_DATA : Int32 = 2

///|
/// `AVMEDIA_TYPE_SUBTITLE`.
pub const AVMEDIA_TYPE_SUBTITLE : Int32 = 3

///|
/// `AV_SAMPLE_FMT_NONE`.
pub const SAMPLE_FMT_NONE : Int32 = -1

///|
/// `AV_SAMPLE_FMT_U8`.
pub const SAMPLE_FMT_U8 : Int32 = 0

///|
/// `AV_SAMPLE_FMT_S16`.
pub const SAMPLE_FMT_S16 : Int32 = 1

///|
/// `AV_SAMPLE_FMT_S32`.
pub const SAMPLE_FMT_S32 : Int32 = 2

///|
/// `AV_SAMPLE_FMT_FLT`.
pub const SAMPLE_FMT_FLT : Int32 = 3

///|
/// `AV_SAMPLE_FMT_FLTP`.
pub const SAMPLE_FMT_FLTP : Int32 = 8

///|
/// `AV_CH_LAYOUT_MONO` (`AV_CH_FRONT_CENTER`).
pub const CHANNEL_LAYOUT_MONO : UInt64 = 4UL

///|
/// `AV_CH_LAYOUT_STEREO` (`AV_CH_FRONT_LEFT|AV_CH_FRONT_RIGHT`).
pub const CHANNEL_LAYOUT_STEREO : UInt64 = 3UL

///|
/// `AV_NOPTS_VALUE` (`INT64_MIN`): unset packet/frame timestamp.
pub const AV_NOPTS_VALUE : Int64 = -9223372036854775808L

///|
/// `AV_PKT_FLAG_KEY`: packet contains a keyframe.
pub const AV_PKT_FLAG_KEY : Int32 = 1

///|
/// Outcome of one `avcodec_receive_frame` attempt. Eagain and Eof are
/// VALUES, not errors; real decode failures raise FFmpegError.
pub(all) enum ReceiveOutcome {
  Frame(@AvUtil.Frame)
  Eagain
  Eof
}

///|
/// Outcome of one `avcodec_receive_packet` attempt. Eagain and Eof are
/// VALUES, not errors; real encode failures raise FFmpegError.
pub(all) enum ReceivePacketOutcome {
  Packet(Packet)
  Eagain
  Eof
}

///|
/// `avcodec_find_encoder(codec_id)` as an associated function.
pub fn Codec::find_encoder(codec_id : Int32) -> Codec? {
  find_encoder(codec_id)
}

///|
/// `avcodec_find_encoder_by_name(name)` as an associated function.
pub fn Codec::find_encoder_by_name(name : Bytes) -> Codec? {
  find_encoder_by_name(name)
}

///|
/// `avcodec_find_decoder(codec_id)` as an associated function.
pub fn Codec::find_decoder(codec_id : Int32) -> Codec? {
  find_decoder(codec_id)
}

///|
/// `avcodec_find_decoder_by_name(name)` as an associated function.
pub fn Codec::find_decoder_by_name(name : Bytes) -> Codec? {
  find_decoder_by_name(name)
}

///|
/// Packet payload alias of `Packet::data`.
pub fn Packet::data_bytes(self : Packet) -> Bytes {
  self.data()
}

///|
/// Allocate a packet pre-filled with a copy of `data` (alias of
/// `Packet::with_data`).
pub fn Packet::from_bytes(
  data : Bytes,
) -> Packet raise @FfmpegRuntime.FFmpegError {
  Packet::with_data(data)
}

///|
/// Open `ctx` as an encoder (`avcodec_open2`). Alias of `CodecContext::open`.
pub fn open_encoder(
  ctx : CodecContext,
  codec : Codec,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  ctx.open(codec)
}

///|
/// Method alias for `open_encoder`.
pub fn CodecContext::open_encoder(
  self : CodecContext,
  codec : Codec,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.open(codec)
}

///|
/// Channel count alias of `CodecContext::channels`.
pub fn CodecContext::nb_channels(self : CodecContext) -> Int32 {
  self.channels()
}

///|
/// Channel count alias of `CodecParameters::channels`.
pub fn CodecParameters::nb_channels(self : CodecParameters) -> Int32 {
  self.channels()
}

///|
/// `avcodec_parameters_from_context` as a CodecContext method.
pub fn CodecContext::parameters_from_context(
  self : CodecContext,
) -> CodecParameters raise @FfmpegRuntime.FFmpegError {
  parameters_from_context(self)
}

///|
/// Method alias for `set_channels`.
pub fn CodecContext::set_nb_channels(
  self : CodecContext,
  channels : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.set_channels(channels)
}

///|
/// Decode/encode more than one frame at once (FF_THREAD_FRAME).
pub const FF_THREAD_FRAME : Int32 = 1

///|
/// Decode/encode more than one part of a single frame at once (FF_THREAD_SLICE).
pub const FF_THREAD_SLICE : Int32 = 2
