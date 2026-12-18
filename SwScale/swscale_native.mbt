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
/// `sws_scale` shim (see glue.c): reads plane pointers/linesizes from
/// the AvUtil Frame contract and returns the output-slice height
/// (`>= 0`) or a negative `AVERROR` code.
#borrow(ctx, src, dst)
extern "C" fn mbt_sws_scale(
  ctx : SwsContext,
  src : @AvUtil.Frame,
  dst : @AvUtil.Frame,
) -> Int32 = "mbt_sws_scale"

// ---------------------------------------------------------------------
// Scaler flags (`enum SwsFlags` in libswscale/swscale.h). Only one
// scaler-selection flag may be active at a time; combine the rest
// freely. Values are the C header's bit assignments.
// ---------------------------------------------------------------------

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
  if src_w <= 0 ||
    src_h <= 0 ||
    dst_w <= 0 ||
    dst_h <= 0 ||
    src_format == AV_PIX_FMT_NONE ||
    dst_format == AV_PIX_FMT_NONE {
    raise @FfmpegRuntime.FFmpegError(
      code=-22,
      message=@FfmpegRuntime.error_message(-22),
    )
  }
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  match
    adopt_sws_context(
      mbt_sws_get_context(
        src_w, src_h, src_format, dst_w, dst_h, dst_format, flags, errbuf,
      ),
    ) {
    Some(ctx) => ctx
    None => {
      let code = errbuf[0]
      let code = if code == 0 { -22 } else { code }
      raise @FfmpegRuntime.FFmpegError(
        code~,
        message=@FfmpegRuntime.error_message(code),
      )
    }
  }
}

///|
/// Explicit, idempotent close; see the type doc. After `close`,
/// `scale` on this context raises `FFmpegError(EINVAL)`.
pub fn SwsContext::close(self : SwsContext) -> Unit {
  mbt_sws_close(self)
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
  @FfmpegRuntime.check(mbt_sws_scale(self, src, dst))
}
