///|
// port-status: smoke
//
// libswscale (`opraying/ffmpeg/SwScale`) — software scaling /
// pixel-format conversion, modelled on rust-ffmpeg's
// `software::scaling` safe layer.
//
// `SwsContext` is a GC-tracked external-object handle owning an
// `SwsContext*` created by `sws_getContext` (see glue.c): dropping the
// last MoonBit reference runs the C finalizer, which calls
// `sws_freeContext` (Class-A finalizer — direct, non-blocking).
// `close()` is the explicit, idempotent alternative.
//
// Pixel formats and scaler flags cross the ABI as plain `Int32`s (the
// `AVPixelFormat` / `SwsFlags` enums are ABI-stable append-only enums in
// libavutil/libswscale); the named constants below carry their C values.
// Struct fields are never read from MoonBit — all `SwsContext` /
// `AVFrame` access happens in glue.c.
//
// **AvUtil Frame contract** (implemented by the AvUtil package; the C
// declarations live in glue.c and are called only from there, because
// `void*` plane pointers have no MoonBit type):
//
// - `mbt_avutil_frame_ptr(handle) -> void*`
// - `mbt_avutil_frame_plane_data(handle, plane) -> void*`
// - `mbt_avutil_frame_plane_linesize(handle, plane) -> Int32`
// - `mbt_avutil_frame_width(handle) -> Int32`
// - `mbt_avutil_frame_height(handle) -> Int32`
// - `mbt_avutil_frame_format(handle) -> Int32`
//
// Not yet:
// - `scale_to_rgba_bytes` convenience — needs a Frame pixel-readback
//   design in AvUtil (plane copy-out), deliberately not invented here.
// - Custom `SwsFilter` vectors / colorspace details (`sws_setColorspaceDetails`)
//   and the dynamic `sws_scale_frame` API — plain exported functions
//   whose shapes the manifest cannot emit yet (see docs/PORTING.md).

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

///|
/// `swscale_version()` — `LIBSWSCALE_VERSION_INT` of the linked libswscale.
extern "C" fn swscale_version() -> UInt32 = "swscale_version"

///|
/// Major version component of `LIBSWSCALE_VERSION_INT`.
pub fn version_major() -> UInt32 {
  (swscale_version() >> 16) & 0xFFU
}

///|
/// Minor version component of `LIBSWSCALE_VERSION_INT`.
pub fn version_minor() -> UInt32 {
  (swscale_version() >> 8) & 0xFFU
}

///|
/// Micro version component of `LIBSWSCALE_VERSION_INT`.
pub fn version_micro() -> UInt32 {
  swscale_version() & 0xFFU
}

// ---------------------------------------------------------------------
// Scaler flags (`enum SwsFlags` in libswscale/swscale.h). Only one
// scaler-selection flag may be active at a time; combine the rest
// freely. Values are the C header's bit assignments.
// ---------------------------------------------------------------------

///|
/// `SWS_FAST_BILINEAR` (1 << 0).
pub const SWS_FAST_BILINEAR : Int32 = 1

///|
/// `SWS_BILINEAR` (1 << 1) — the usual default scaler.
pub const SWS_BILINEAR : Int32 = 2

///|
/// `SWS_BICUBIC` (1 << 2).
pub const SWS_BICUBIC : Int32 = 4

///|
/// `SWS_X` (1 << 3) — experimental.
pub const SWS_X : Int32 = 8

///|
/// `SWS_POINT` (1 << 4) — nearest neighbour.
pub const SWS_POINT : Int32 = 16

///|
/// `SWS_AREA` (1 << 5) — area averaging (good for downscaling).
pub const SWS_AREA : Int32 = 32

///|
/// `SWS_BICUBLIN` (1 << 6).
pub const SWS_BICUBLIN : Int32 = 64

///|
/// `SWS_GAUSS` (1 << 7).
pub const SWS_GAUSS : Int32 = 128

///|
/// `SWS_SINC` (1 << 8).
pub const SWS_SINC : Int32 = 256

///|
/// `SWS_LANCZOS` (1 << 9).
pub const SWS_LANCZOS : Int32 = 512

///|
/// `SWS_SPLINE` (1 << 10).
pub const SWS_SPLINE : Int32 = 1024

///|
/// `SWS_STRICT` (1 << 11) — error out on underspecified conversions.
pub const SWS_STRICT : Int32 = 2048

///|
/// `SWS_PRINT_INFO` (1 << 12) — verbose libav log of scaling parameters.
pub const SWS_PRINT_INFO : Int32 = 4096

///|
/// `SWS_FULL_CHR_H_INT` (1 << 13).
pub const SWS_FULL_CHR_H_INT : Int32 = 8192

///|
/// `SWS_FULL_CHR_H_INP` (1 << 14).
pub const SWS_FULL_CHR_H_INP : Int32 = 16384

///|
/// `SWS_ACCURATE_RND` (1 << 18) — bit-exact rounding.
pub const SWS_ACCURATE_RND : Int32 = 262144

///|
/// `SWS_BITEXACT` (1 << 19) — force bit-exact output.
pub const SWS_BITEXACT : Int32 = 524288

///|
/// `SWS_UNSTABLE` (1 << 20) — allow experimental code paths (testing only).
pub const SWS_UNSTABLE : Int32 = 1048576

// ---------------------------------------------------------------------
// Common pixel formats (`enum AVPixelFormat` in libavutil/pixfmt.h).
// The full enum crosses as Int32; these are the formats scaling
// callers reach for most. Values are ABI-stable.
// ---------------------------------------------------------------------

///|
/// `AV_PIX_FMT_NONE` (-1) — sentinel; rejected by `get_context`.
pub const AV_PIX_FMT_NONE : Int32 = -1

///|
/// `AV_PIX_FMT_YUV420P` (0) — planar YUV 4:2:0.
pub const AV_PIX_FMT_YUV420P : Int32 = 0

///|
/// `AV_PIX_FMT_RGB24` (2) — packed RGB 8:8:8.
pub const AV_PIX_FMT_RGB24 : Int32 = 2

///|
/// `AV_PIX_FMT_BGR24` (3) — packed BGR 8:8:8.
pub const AV_PIX_FMT_BGR24 : Int32 = 3

///|
/// `AV_PIX_FMT_YUV422P` (4) — planar YUV 4:2:2.
pub const AV_PIX_FMT_YUV422P : Int32 = 4

///|
/// `AV_PIX_FMT_GRAY8` (8) — 8-bit grayscale.
pub const AV_PIX_FMT_GRAY8 : Int32 = 8

///|
/// `AV_PIX_FMT_NV12` (23) — planar YUV 4:2:0 with interleaved chroma.
pub const AV_PIX_FMT_NV12 : Int32 = 23

///|
/// `AV_PIX_FMT_RGBA` (26) — packed RGBA 8:8:8:8.
pub const AV_PIX_FMT_RGBA : Int32 = 26

///|
/// `AV_PIX_FMT_BGRA` (28) — packed BGRA 8:8:8:8.
pub const AV_PIX_FMT_BGRA : Int32 = 28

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
