///|
// JS/Wasm backend for opraying/ffmpeg/SwScale.

///|
fn swscale_version() -> UInt32 {
  if @FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.wasm_call0("mbt_wasm_swscale_version").reinterpret_as_uint()
  } else {
    0U
  }
}

///|
pub struct SwsContext {
  priv mut closed : Bool
}

///|
pub fn get_context(
  _src_w : Int32,
  _src_h : Int32,
  _src_fmt : Int32,
  _dst_w : Int32,
  _dst_h : Int32,
  _dst_fmt : Int32,
  _flags : Int32,
) -> SwsContext raise @FfmpegRuntime.FFmpegError {
  if !@FfmpegRuntime.is_wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized("SwScale::get_context")
  }
  { closed: false, }
}

///|
pub fn SwsContext::close(self : SwsContext) -> Unit {
  self.closed = true
}

///|
pub fn SwsContext::scale(
  self : SwsContext,
  _src : @AvUtil.Frame,
  _dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("SwScale::scale")
}
