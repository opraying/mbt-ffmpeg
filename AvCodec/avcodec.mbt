///|
// port-status: smoke
//
// libavcodec (`opraying/ffmpeg/AvCodec`) — day-one slice: version queries,
// codec-id names, and decoder-by-name existence. AVCodecContext / packet /
// frame send-receive decoding lands in the AvCodec port milestone
// (docs/PORTING.md); the long-term overlay mirrors rust-ffmpeg's
// `Decoder`/`Encoder` builders (docs/ARCHITECTURE.md).

///|
/// `LIBAVCODEC_VERSION_INT` of the linked libavcodec.
extern "C" fn avcodec_version() -> UInt32 = "avcodec_version"

///|
/// `avcodec_get_name(codec_id)` copied out in C (libav-owned string).
extern "C" fn mbt_avcodec_name_bytes(codec_id : Int32) -> Bytes = "mbt_avcodec_name_bytes"

///|
/// Existence probe for `avcodec_find_decoder_by_name`:
/// `1` found, `0` not found, `< 0` conversion error (e.g. interior NUL).
#borrow(name)
extern "C" fn mbt_avcodec_find_decoder_by_name(name : Bytes) -> Int32 = "mbt_avcodec_find_decoder_by_name"

///|
/// Major version component of `LIBAVCODEC_VERSION_INT`.
pub fn version_major() -> UInt32 {
  (avcodec_version() >> 16) & 0xFFU
}

///|
/// Minor version component of `LIBAVCODEC_VERSION_INT`.
pub fn version_minor() -> UInt32 {
  (avcodec_version() >> 8) & 0xFFU
}

///|
/// Micro version component of `LIBAVCODEC_VERSION_INT`.
pub fn version_micro() -> UInt32 {
  avcodec_version() & 0xFFU
}

///|
/// Canonical FFmpeg name for a codec id (e.g. `"aac"`, `"h264"`), or
/// `"unknown"`-style text for unregistered ids per libavcodec.
pub fn codec_name(codec_id : Int32) -> String {
  @utf8.decode_lossy(mbt_avcodec_name_bytes(codec_id))
}

///|
/// `error_message` passthrough via FfmpegRuntime (shared av_strerror impl).
pub fn error_message(code : Int32) -> String {
  @FfmpegRuntime.error_message(code)
}

///|
/// Whether a decoder is registered under `name` (UTF-8 bytes).
pub fn decoder_exists(name : Bytes) -> Bool {
  mbt_avcodec_find_decoder_by_name(name) == 1
}
