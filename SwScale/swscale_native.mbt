///|
// Native backend for opraying/ffmpeg/SwScale (libswscale C glue).

///|
extern "C" fn swscale_version() -> UInt32 = "swscale_version"

///|
/// GC-tracked handle owning an `SwsContext*`. Not `#external`: the value
/// is a MoonBit external-object payload and `#external` would suppress
/// the decref that runs the `sws_freeContext` finalizer.
pub type SwsContext

///|
/// FFI stand-in for a nullable handle. `Option` of a GC type has no C ABI,
/// so C returns NULL or the wrapped handle as this `#external` type and
/// `adopt_sws_context` turns it into `SwsContext?`.
#external
priv type NullableSwsContext

///|
/// `sws_getContext` shim (see glue.c). `errbuf` is a 1-element
/// FixedArray used as the AVERROR out-channel.
#borrow(errbuf)
extern "C" fn mbt_sws_get_context(
  src_w : Int32,
  src_h : Int32,
  src_format : Int32,
  dst_w : Int32,
  dst_h : Int32,
  dst_format : Int32,
  flags : Int32,
  errbuf : FixedArray[Int32],
) -> NullableSwsContext = "mbt_sws_get_context"

///|
#borrow(p)
extern "C" fn mbt_sws_is_null(p : NullableSwsContext) -> Int32 = "mbt_sws_is_null"

///|
/// Reinterpret a non-NULL nullable handle as the owned GC handle type
/// (same pointer; the C side already wrapped it as an external object).
#borrow(p)
extern "C" fn mbt_sws_assume_context(p : NullableSwsContext) -> SwsContext = "mbt_sws_assume_context"

///|
/// Adopt a nullable C result; `None` iff the C pointer was NULL.
fn adopt_sws_context(p : NullableSwsContext) -> SwsContext? {
  if mbt_sws_is_null(p) != 0 {
    None
  } else {
    Some(mbt_sws_assume_context(p))
  }
}

///|
/// Explicitly free the context (idempotent). The GC finalizer frees it
/// on drop if this is never called.
#borrow(ctx)
extern "C" fn mbt_sws_close(ctx : SwsContext) -> Unit = "mbt_sws_close"

///|
#borrow(ctx)
extern "C" fn mbt_sws_get_cached_context(
  ctx : SwsContext,
  src_w : Int32,
  src_h : Int32,
  src_format : Int32,
  dst_w : Int32,
  dst_h : Int32,
  dst_format : Int32,
  flags : Int32,
) -> Int32 = "mbt_sws_get_cached_context"

///|
#borrow(ctx)
extern "C" fn mbt_sws_src_width(ctx : SwsContext) -> Int32 = "mbt_sws_src_width"

///|
#borrow(ctx)
extern "C" fn mbt_sws_src_height(ctx : SwsContext) -> Int32 = "mbt_sws_src_height"

///|
#borrow(ctx)
extern "C" fn mbt_sws_src_format(ctx : SwsContext) -> Int32 = "mbt_sws_src_format"

///|
#borrow(ctx)
extern "C" fn mbt_sws_dst_width(ctx : SwsContext) -> Int32 = "mbt_sws_dst_width"

///|
#borrow(ctx)
extern "C" fn mbt_sws_dst_height(ctx : SwsContext) -> Int32 = "mbt_sws_dst_height"

///|
#borrow(ctx)
extern "C" fn mbt_sws_dst_format(ctx : SwsContext) -> Int32 = "mbt_sws_dst_format"

///|
#borrow(ctx)
extern "C" fn mbt_sws_flags(ctx : SwsContext) -> Int32 = "mbt_sws_flags"

///|
extern "C" fn mbt_sws_is_supported_input(pix_fmt : Int32) -> Int32 = "mbt_sws_is_supported_input"

///|
extern "C" fn mbt_sws_is_supported_output(pix_fmt : Int32) -> Int32 = "mbt_sws_is_supported_output"

///|
extern "C" fn mbt_sws_is_supported_endianness_conversion(
  pix_fmt : Int32,
) -> Int32 = "mbt_sws_is_supported_endianness_conversion"

///|
#borrow(ctx)
extern "C" fn mbt_sws_set_colorspace_details(
  ctx : SwsContext,
  src_cs : Int32,
  src_range : Int32,
  dst_cs : Int32,
  dst_range : Int32,
  brightness : Int32,
  contrast : Int32,
  saturation : Int32,
) -> Int32 = "mbt_sws_set_colorspace_details"

///|
/// `sws_scale` shim (see glue.c): reads plane pointers/linesizes from
/// the AvUtil Frame contract and returns the output-slice height
/// (`>= 0`) or a negative `AVERROR` code.
#borrow(ctx, src, dst)
extern "C" fn mbt_sws_scale(
  ctx : SwsContext,
  src : @AvUtil.Frame,
  dst : @AvUtil.Frame,
  src_slice_y : Int32,
  src_slice_h : Int32,
) -> Int32 = "mbt_sws_scale"

///|
#borrow(ctx, dst, src)
extern "C" fn mbt_sws_scale_frame(
  ctx : SwsContext,
  dst : @AvUtil.Frame,
  src : @AvUtil.Frame,
) -> Int32 = "mbt_sws_scale_frame"

///|
fn raise_from_errbuf(
  errbuf : FixedArray[Int32],
) -> SwsContext raise @FfmpegRuntime.FFmpegError {
  let code = if errbuf[0] == 0 {
    @FfmpegRuntime.averror_einval()
  } else {
    errbuf[0]
  }
  raise @FfmpegRuntime.FFmpegError(
    code~,
    message=@FfmpegRuntime.error_message(code),
  )
}

///|
/// Create a scaling context for a fixed src→dst geometry/format pair
/// (`sws_getContext` with default filters and no scaler parameters).
///
/// Dimensions must be positive and formats must not be
/// `AV_PIX_FMT_NONE`; violations raise `FFmpegError(EINVAL)` without
/// entering libswscale. Any other libav failure to allocate the
/// context (unsupported format pair, …) raises `FFmpegError` with the
/// libav code. The returned handle owns the context (finalizer calls
/// `sws_freeContext` on drop).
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
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  match
    adopt_sws_context(
      mbt_sws_get_context(
        src_w, src_h, src_format, dst_w, dst_h, dst_format, flags, errbuf,
      ),
    ) {
    Some(ctx) => ctx
    None => raise_from_errbuf(errbuf)
  }
}

///|
/// Explicit, idempotent close; see the type doc. After `close`,
/// `scale` / `scale_frame` on this context raise `FFmpegError(EINVAL)`.
pub fn SwsContext::close(self : SwsContext) -> Unit {
  mbt_sws_close(self)
}

///|
/// Reconfigure this context in place (`sws_getCachedContext`). When the
/// new geometry/format/flags match the current ones the existing scaler
/// is reused; otherwise the inner `SwsContext*` is freed and replaced.
/// Raises `FFmpegError(EINVAL)` on a closed handle, non-positive
/// dimensions, `AV_PIX_FMT_NONE`, or allocation failure.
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
  check_sws_geometry(src_w, src_h, src_format, dst_w, dst_h, dst_format)
  @FfmpegRuntime.check(
    mbt_sws_get_cached_context(
      self, src_w, src_h, src_format, dst_w, dst_h, dst_format, flags,
    ),
  )
}

///|
pub fn SwsContext::src_width(self : SwsContext) -> Int32 {
  mbt_sws_src_width(self)
}

///|
pub fn SwsContext::src_height(self : SwsContext) -> Int32 {
  mbt_sws_src_height(self)
}

///|
pub fn SwsContext::src_format(self : SwsContext) -> Int32 {
  mbt_sws_src_format(self)
}

///|
pub fn SwsContext::dst_width(self : SwsContext) -> Int32 {
  mbt_sws_dst_width(self)
}

///|
pub fn SwsContext::dst_height(self : SwsContext) -> Int32 {
  mbt_sws_dst_height(self)
}

///|
pub fn SwsContext::dst_format(self : SwsContext) -> Int32 {
  mbt_sws_dst_format(self)
}

///|
pub fn SwsContext::flags(self : SwsContext) -> Int32 {
  mbt_sws_flags(self)
}

///|
/// Whether `pix_fmt` is a supported libswscale *input* (`sws_isSupportedInput`).
pub fn is_supported_input(pix_fmt : Int32) -> Bool {
  mbt_sws_is_supported_input(pix_fmt) != 0
}

///|
/// Whether `pix_fmt` is a supported libswscale *output* (`sws_isSupportedOutput`).
pub fn is_supported_output(pix_fmt : Int32) -> Bool {
  mbt_sws_is_supported_output(pix_fmt) != 0
}

///|
/// Whether an endianness conversion exists for `pix_fmt`
/// (`sws_isSupportedEndiannessConversion`).
pub fn is_supported_endianness_conversion(pix_fmt : Int32) -> Bool {
  mbt_sws_is_supported_endianness_conversion(pix_fmt) != 0
}

///|
/// Apply YUV↔RGB coefficients and full/limited range (`sws_setColorspaceDetails`).
/// `src_full_range` / `dst_full_range` are JPEG (true) vs MPEG (false).
/// `brightness` / `contrast` / `saturation` are 16.16 fixed point
/// (identity contrast/saturation is `1 << 16` = 65536).
pub fn SwsContext::set_colorspace_details(
  self : SwsContext,
  src_colorspace : Int32,
  src_full_range : Bool,
  dst_colorspace : Int32,
  dst_full_range : Bool,
  brightness : Int32,
  contrast : Int32,
  saturation : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let src_range : Int32 = if src_full_range { 1 } else { 0 }
  let dst_range : Int32 = if dst_full_range { 1 } else { 0 }
  @FfmpegRuntime.check(
    mbt_sws_set_colorspace_details(
      self, src_colorspace, src_range, dst_colorspace, dst_range, brightness, contrast,
      saturation,
    ),
  )
}

///|
/// Scale `src` into `dst` (`sws_scale` over the whole frame).
///
/// Both frames must match the geometry/format this context was
/// created with, and carry allocated plane data; violations raise
/// `FFmpegError(EINVAL)` from the glue checks rather than invoking
/// undefined libswscale behaviour. A closed context likewise raises.
pub fn SwsContext::scale(
  self : SwsContext,
  src : @AvUtil.Frame,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_sws_scale(self, src, dst, 0, src.height()))
}

///|
/// Scale a horizontal source slice (`sws_scale` with `srcSliceY` /
/// `srcSliceH`). Slices must be sequential; `src_slice_y + src_slice_h`
/// must not exceed the source height.
pub fn SwsContext::scale_slice(
  self : SwsContext,
  src : @AvUtil.Frame,
  src_slice_y : Int32,
  src_slice_h : Int32,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_sws_scale(self, src, dst, src_slice_y, src_slice_h))
}

///|
/// Frame-to-frame scale (`sws_scale_frame`). Destination buffers may be
/// unallocated: the scaler fills width/height/format from this context
/// and allocates planes. Source must already have plane data.
pub fn SwsContext::scale_frame(
  self : SwsContext,
  src : @AvUtil.Frame,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_sws_scale_frame(self, dst, src))
}
