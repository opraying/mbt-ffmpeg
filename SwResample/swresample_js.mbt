///|
// JS/Wasm backend for opraying/ffmpeg/SwResample.

///|
fn swresample_version() -> UInt32 {
  if @FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.wasm_call0("mbt_wasm_swresample_version").reinterpret_as_uint()
  } else {
    0U
  }
}

///|
pub fn configuration() -> Bytes {
  @utf8.encode("js-wasm (uninitialized)")
}

///|
pub struct Context {
  priv mut closed : Bool
}

///|
pub fn open(_params : Params) -> Context raise @FfmpegRuntime.FFmpegError {
  if !@FfmpegRuntime.is_wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized("SwResample::open")
  }
  { closed: false, }
}

///|
pub fn Context::close(self : Context) -> Unit {
  self.closed = true
}

///|
pub fn prepare_audio_frame(
  _frame : @AvUtil.Frame,
  _channel_layout : UInt64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  raise @FfmpegRuntime.FFmpegError::not_initialized(
    "SwResample::prepare_audio_frame",
  )
}

///|
pub fn Context::convert(
  self : Context,
  _input : @AvUtil.Frame,
) -> @AvUtil.Frame? raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    return None
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("SwResample::convert")
}

///|
pub fn Context::flush(
  self : Context,
) -> @AvUtil.Frame? raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    return None
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("SwResample::flush")
}

///|
pub fn Context::get_delay(self : Context, _base : Int64) -> Int64 {
  if self.closed {
    0L
  } else {
    0L
  }
}

///|
pub fn Context::get_out_samples(
  self : Context,
  _in_samples : Int32,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized(
    "SwResample::get_out_samples",
  )
}

///|
pub fn Context::estimate_out_samples(
  self : Context,
  _in_samples : Int32,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized(
    "SwResample::estimate_out_samples",
  )
}
