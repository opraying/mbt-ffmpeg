///|
// Native backend for FfmpegRuntime (linked against libavutil).

///|
extern "C" fn mbt_ffmpeg_error_bytes(errnum : Int32) -> Bytes = "mbt_ffmpeg_error_bytes"

///|
extern "C" fn mbt_ffmpeg_averror_eof() -> Int32 = "mbt_ffmpeg_averror_eof"

///|
extern "C" fn mbt_ffmpeg_averror_eagain() -> Int32 = "mbt_ffmpeg_averror_eagain"

///|
extern "C" fn mbt_ffmpeg_averror_einval() -> Int32 = "mbt_ffmpeg_averror_einval"

///|
extern "C" fn mbt_ffmpeg_averror_enomem() -> Int32 = "mbt_ffmpeg_averror_enomem"

///|
extern "C" fn mbt_ffmpeg_averror_enoent() -> Int32 = "mbt_ffmpeg_averror_enoent"

///|
extern "C" fn mbt_ffmpeg_averror_enosys() -> Int32 = "mbt_ffmpeg_averror_enosys"

///|
extern "C" fn mbt_ffmpeg_averror_invaliddata() -> Int32 = "mbt_ffmpeg_averror_invaliddata"

///|
extern "C" fn mbt_ffmpeg_averror_decoder_not_found() -> Int32 = "mbt_ffmpeg_averror_decoder_not_found"

///|
extern "C" fn mbt_ffmpeg_averror_demuxer_not_found() -> Int32 = "mbt_ffmpeg_averror_demuxer_not_found"

///|
fn runtime_error_message(code : Int32) -> String {
  @utf8.decode_lossy(mbt_ffmpeg_error_bytes(code))
}

///|
fn runtime_averror_eof() -> Int32 {
  mbt_ffmpeg_averror_eof()
}

///|
fn runtime_averror_eagain() -> Int32 {
  mbt_ffmpeg_averror_eagain()
}

///|
fn runtime_averror_einval() -> Int32 {
  mbt_ffmpeg_averror_einval()
}

///|
fn runtime_averror_enomem() -> Int32 {
  mbt_ffmpeg_averror_enomem()
}

///|
fn runtime_averror_enoent() -> Int32 {
  mbt_ffmpeg_averror_enoent()
}

///|
fn runtime_averror_enosys() -> Int32 {
  mbt_ffmpeg_averror_enosys()
}

///|
fn runtime_averror_invaliddata() -> Int32 {
  mbt_ffmpeg_averror_invaliddata()
}

///|
fn runtime_averror_decoder_not_found() -> Int32 {
  mbt_ffmpeg_averror_decoder_not_found()
}

///|
fn runtime_averror_demuxer_not_found() -> Int32 {
  mbt_ffmpeg_averror_demuxer_not_found()
}

///|
fn runtime_backend_name() -> String {
  "native"
}

///|
fn runtime_is_wasm_ready() -> Bool {
  true
}
