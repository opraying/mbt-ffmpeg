///|
// JS/Wasm backend for opraying/ffmpeg/SwScale.
//
// C-backed operations talk to `globalThis.__mbt_ffmpeg_wasm` (see
// FfmpegRuntime/runtime_js.mbt and wasm/bridge.mjs). Missing exports or
// an unloaded module raise `FFmpegError::not_initialized`. Query helpers
// (`is_supported_*`) fall back to a conservative software-format table
// so they stay usable without the Wasm module.

///|
fn swscale_version() -> UInt32 {
  if @FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.wasm_call0("mbt_wasm_swscale_version").reinterpret_as_uint()
  } else {
    0U
  }
}

///|
extern "js" fn js_sws_call1(name : String, a0 : Int32) -> Int32 =
  #| (name, a0) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   try { return b.call(name, a0 | 0) | 0; }
  #|   catch { return -1347179086; }
  #| }

///|
/// JS-side scaler handle. Geometry is tracked here so `get_cached_context`
/// can reconfigure without a live Wasm `SwsContext*`; actual scaling still
/// requires the Wasm module (and coordinator-owned `wasm/` exports).
pub struct SwsContext {
  priv mut closed : Bool
  priv mut src_w : Int32
  priv mut src_h : Int32
  priv mut src_format : Int32
  priv mut dst_w : Int32
  priv mut dst_h : Int32
  priv mut dst_format : Int32
  priv mut flags : Int32
}

///|
fn require_wasm(op : String) -> Unit raise @FfmpegRuntime.FFmpegError {
  if !@FfmpegRuntime.is_wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized(op)
  }
}

///|
fn known_sws_format(pix_fmt : Int32) -> Bool {
  pix_fmt == AV_PIX_FMT_YUV420P ||
  pix_fmt == AV_PIX_FMT_RGB24 ||
  pix_fmt == AV_PIX_FMT_BGR24 ||
  pix_fmt == AV_PIX_FMT_YUV422P ||
  pix_fmt == AV_PIX_FMT_GRAY8 ||
  pix_fmt == AV_PIX_FMT_NV12 ||
  pix_fmt == AV_PIX_FMT_RGBA ||
  pix_fmt == AV_PIX_FMT_BGRA
}

///|
pub fn get_context(
  src_w : Int32,
  src_h : Int32,
  src_format : Int32,
  dst_w : Int32,
  dst_h : Int32,
  dst_format : Int32,
  flags : Int32,
) -> SwsContext raise @FfmpegRuntime.FFmpegError {
  check_sws_geometry(src_w, src_h, src_format, dst_w, dst_h, dst_format)
  require_wasm("SwScale::get_context")
  { closed: false, src_w, src_h, src_format, dst_w, dst_h, dst_format, flags, }
}

///|
pub fn SwsContext::close(self : SwsContext) -> Unit {
  self.closed = true
}

///|
pub fn SwsContext::get_cached_context(
  self : SwsContext,
  src_w : Int32,
  src_h : Int32,
  src_format : Int32,
  dst_w : Int32,
  dst_h : Int32,
  dst_format : Int32,
  flags : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  check_sws_geometry(src_w, src_h, src_format, dst_w, dst_h, dst_format)
  require_wasm("SwScale::get_cached_context")
  self.src_w = src_w
  self.src_h = src_h
  self.src_format = src_format
  self.dst_w = dst_w
  self.dst_h = dst_h
  self.dst_format = dst_format
  self.flags = flags
}

///|
pub fn SwsContext::src_width(self : SwsContext) -> Int32 {
  if self.closed {
    0
  } else {
    self.src_w
  }
}

///|
pub fn SwsContext::src_height(self : SwsContext) -> Int32 {
  if self.closed {
    0
  } else {
    self.src_h
  }
}

///|
pub fn SwsContext::src_format(self : SwsContext) -> Int32 {
  if self.closed {
    AV_PIX_FMT_NONE
  } else {
    self.src_format
  }
}

///|
pub fn SwsContext::dst_width(self : SwsContext) -> Int32 {
  if self.closed {
    0
  } else {
    self.dst_w
  }
}

///|
pub fn SwsContext::dst_height(self : SwsContext) -> Int32 {
  if self.closed {
    0
  } else {
    self.dst_h
  }
}

///|
pub fn SwsContext::dst_format(self : SwsContext) -> Int32 {
  if self.closed {
    AV_PIX_FMT_NONE
  } else {
    self.dst_format
  }
}

///|
pub fn SwsContext::flags(self : SwsContext) -> Int32 {
  if self.closed {
    0
  } else {
    self.flags
  }
}

///|
fn wasm_or_known(export_name : String, pix_fmt : Int32) -> Bool {
  if @FfmpegRuntime.is_wasm_ready() {
    let rc = js_sws_call1(export_name, pix_fmt)
    if rc == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
      return known_sws_format(pix_fmt)
    }
    return rc != 0
  }
  known_sws_format(pix_fmt)
}

///|
pub fn is_supported_input(pix_fmt : Int32) -> Bool {
  if pix_fmt == AV_PIX_FMT_NONE {
    return false
  }
  wasm_or_known("mbt_wasm_sws_is_supported_input", pix_fmt)
}

///|
pub fn is_supported_output(pix_fmt : Int32) -> Bool {
  if pix_fmt == AV_PIX_FMT_NONE {
    return false
  }
  wasm_or_known("mbt_wasm_sws_is_supported_output", pix_fmt)
}

///|
pub fn is_supported_endianness_conversion(pix_fmt : Int32) -> Bool {
  if pix_fmt == AV_PIX_FMT_NONE {
    return false
  }
  if @FfmpegRuntime.is_wasm_ready() {
    let rc = js_sws_call1(
      "mbt_wasm_sws_is_supported_endianness_conversion", pix_fmt,
    )
    if rc != @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
      return rc != 0
    }
  }
  false
}

///|
pub fn SwsContext::set_colorspace_details(
  self : SwsContext,
  _src_colorspace : Int32,
  _src_full_range : Bool,
  _dst_colorspace : Int32,
  _dst_full_range : Bool,
  _brightness : Int32,
  _contrast : Int32,
  _saturation : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized(
    "SwScale::set_colorspace_details",
  )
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

///|
pub fn SwsContext::scale_slice(
  self : SwsContext,
  _src : @AvUtil.Frame,
  _src_slice_y : Int32,
  _src_slice_h : Int32,
  _dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("SwScale::scale_slice")
}

///|
pub fn SwsContext::scale_frame(
  self : SwsContext,
  _src : @AvUtil.Frame,
  _dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("SwScale::scale_frame")
}
