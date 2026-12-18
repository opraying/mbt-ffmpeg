///|
// JS/Wasm backend for opraying/ffmpeg/SwResample.
//
// Version queries delegate to `globalThis.__mbt_ffmpeg_wasm` when the
// Emscripten module is loaded (`mbt_wasm_swresample_version`). Full
// resample/convert C-ABI exports live in the coordinator-owned
// `wasm/mbt_ffmpeg_wasm.c`; until those land, C-backed operations raise
// `FFmpegError::not_initialized`. Shared helpers (sample formats,
// channel layouts, `pcm_buffer_size`) are pure MoonBit and work without
// Wasm.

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
  if @FfmpegRuntime.is_wasm_ready() {
    let s = @FfmpegRuntime.wasm_call_string0(
      "mbt_wasm_swresample_configuration",
    )
    if !s.is_empty() {
      return @utf8.encode(s)
    }
  }
  @utf8.encode("js-wasm (uninitialized)")
}

///|
pub struct Context {
  priv mut closed : Bool
}

///|
pub fn Context::open(
  params : Params,
) -> Context raise @FfmpegRuntime.FFmpegError {
  if !params_are_valid(params) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !@FfmpegRuntime.is_wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized("SwResample::open")
  }
  // Handle is a JS stub until coordinator-owned wasm exports for
  // swr_alloc_set_opts2 land; convert/flush still raise not_initialized.
  { closed: false, }
}

///|
pub fn Context::close(self : Context) -> Unit {
  self.closed = true
}

///|
pub fn Context::is_initialized(self : Context) -> Bool {
  !self.closed && @FfmpegRuntime.is_wasm_ready()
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
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("SwResample::convert")
}

///|
pub fn Context::convert_frame(
  self : Context,
  _src : @AvUtil.Frame,
  _dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("SwResample::convert_frame")
}

///|
pub fn Context::flush(
  self : Context,
  _out : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("SwResample::flush")
}

///|
pub fn Context::get_delay(self : Context, _base : Int64) -> Int64 {
  let _ = self.closed
  0L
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
pub fn Context::convert_bytes(
  self : Context,
  _src : Bytes,
  in_samples : Int32,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  if self.closed || in_samples < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("SwResample::convert_bytes")
}
