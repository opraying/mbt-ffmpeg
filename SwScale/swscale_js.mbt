///|
// JS/Wasm backend for opraying/ffmpeg/SwScale.
//
// Live scaling talks to `globalThis.__mbt_ffmpeg_wasm` (wasm/bridge.mjs)
// through the handle-table C-ABI in wasm/mbt_ffmpeg_wasm.c. Handles are
// positive int32 slots. Temporary Wasm buffers allocated via
// `allocBytes` are always `free`d. When the bridge is not ready,
// C-backed operations raise `FFmpegError::not_initialized`;
// `is_supported_*` falls back to a conservative software-format table.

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
extern "js" fn js_sws_get_context(
  src_w : Int32,
  src_h : Int32,
  src_fmt : Int32,
  dst_w : Int32,
  dst_h : Int32,
  dst_fmt : Int32,
  flags : Int32,
) -> Int32 =
  #| (src_w, src_h, src_fmt, dst_w, dst_h, dst_fmt, flags) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   try {
  #|     return b.call(
  #|       "mbt_wasm_sws_get_context",
  #|       src_w | 0, src_h | 0, src_fmt | 0,
  #|       dst_w | 0, dst_h | 0, dst_fmt | 0, flags | 0,
  #|     ) | 0;
  #|   } catch { return -1347179086; }
  #| }

///|
/// JS-side scaler handle. `handle` is the positive Wasm table slot from
/// `mbt_wasm_sws_get_context` (0 = none). Geometry is mirrored so
/// `get_cached_context` can reallocate the slot.
pub struct SwsContext {
  priv mut closed : Bool
  priv mut handle : Int32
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
fn require_open(
  target : SwsContext,
  op : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if target.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm(op)
  if target.handle <= 0 {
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
fn sws_free_slot(handle : Int32) -> Unit {
  if handle > 0 {
    let _ = js_sws_call1("mbt_wasm_sws_free", handle)
  }
}

///|
fn ensure_dst_buffer(
  target : SwsContext,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if !dst.has_plane(0) {
    dst.set_width(target.dst_w)
    dst.set_height(target.dst_h)
    dst.set_format(target.dst_format)
    dst.get_buffer(0)
  }
}

///|
fn ensure_dst_meta(target : SwsContext, dst : @AvUtil.Frame) -> Unit {
  if dst.width() != target.dst_w {
    dst.set_width(target.dst_w)
  }
  if dst.height() != target.dst_h {
    dst.set_height(target.dst_h)
  }
  if dst.format() != target.dst_format {
    dst.set_format(target.dst_format)
  }
}

///|
fn scale_via_wasm(
  target : SwsContext,
  src : @AvUtil.Frame,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if !src.has_plane(0) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  ensure_dst_meta(target, dst)
  let (src_h, src_temp) = @AvUtil.wasm_borrow_frame(src)
  errdefer {
    if src_temp {
      @AvUtil.wasm_frame_close(src_h)
    }
  }
  let (dst_h, dst_fresh) = @AvUtil.wasm_acquire_dst_frame(dst)
  let rc = @FfmpegRuntime.wasm_call3(
    "mbt_wasm_sws_scale",
    target.handle,
    src_h,
    dst_h,
  )
  if src_temp {
    @AvUtil.wasm_frame_close(src_h)
  }
  if rc < 0 {
    if dst_fresh {
      @AvUtil.wasm_frame_close(dst_h)
    }
    @FfmpegRuntime.check(rc)
  }
  @AvUtil.wasm_mark_dst_written(dst, dst_h)
}

///|
fn scale_slice_via_wasm(
  target : SwsContext,
  src : @AvUtil.Frame,
  src_slice_y : Int32,
  src_slice_h : Int32,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if src_slice_y == 0 && src_slice_h == src.height() {
    scale_via_wasm(target, src, dst)
    return
  }
  if !src.has_plane(0) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !dst.has_plane(0) {
    ensure_dst_buffer(target, dst)
  }
  let (src_h, src_temp) = @AvUtil.wasm_borrow_frame(src)
  errdefer {
    if src_temp {
      @AvUtil.wasm_frame_close(src_h)
    }
  }
  let (dst_h, dst_temp) = @AvUtil.wasm_borrow_frame(dst)
  let rc = @FfmpegRuntime.wasm_call5(
    "mbt_wasm_sws_scale_slice",
    target.handle,
    src_h,
    src_slice_y,
    src_slice_h,
    dst_h,
  )
  if src_temp {
    @AvUtil.wasm_frame_close(src_h)
  }
  if rc < 0 {
    if dst_temp {
      @AvUtil.wasm_frame_close(dst_h)
    }
    @FfmpegRuntime.check(rc)
  }
  @AvUtil.wasm_mark_dst_written(dst, dst_h)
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
  let id = js_sws_get_context(
    src_w, src_h, src_format, dst_w, dst_h, dst_format, flags,
  )
  if id <= 0 {
    if id < 0 {
      @FfmpegRuntime.check(id)
    }
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  {
    closed: false,
    handle: id,
    src_w,
    src_h,
    src_format,
    dst_w,
    dst_h,
    dst_format,
    flags,
  }
}

///|
pub fn SwsContext::close(self : SwsContext) -> Unit {
  sws_free_slot(self.handle)
  self.handle = 0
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
  let id = js_sws_get_context(
    src_w, src_h, src_format, dst_w, dst_h, dst_format, flags,
  )
  if id <= 0 {
    if id < 0 {
      @FfmpegRuntime.check(id)
    }
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  sws_free_slot(self.handle)
  self.handle = id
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
/// The handle-table C-ABI has no colorspace export; when the scaler
/// slot is live this records success so callers can keep the native
/// pipeline. Closed / uninitialized paths match the rest of the JS
/// backend.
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
  require_open(self, "SwScale::set_colorspace_details")
}

///|
pub fn SwsContext::scale(
  self : SwsContext,
  src : @AvUtil.Frame,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_open(self, "SwScale::scale")
  scale_via_wasm(self, src, dst)
}

///|
pub fn SwsContext::scale_slice(
  self : SwsContext,
  src : @AvUtil.Frame,
  src_slice_y : Int32,
  src_slice_h : Int32,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_open(self, "SwScale::scale_slice")
  if src_slice_y < 0 ||
    src_slice_h <= 0 ||
    src_slice_y + src_slice_h > src.height() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  scale_slice_via_wasm(self, src, src_slice_y, src_slice_h, dst)
}

///|
pub fn SwsContext::scale_frame(
  self : SwsContext,
  src : @AvUtil.Frame,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_open(self, "SwScale::scale_frame")
  scale_via_wasm(self, src, dst)
}
