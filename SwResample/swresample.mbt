///|
// port-status: smoke
//
// libswresample (`opraying/ffmpeg/SwResample`) — audio resampling,
// sample-format conversion and channel remixing.
//
// - **Overlay**: owning `Context` handle over `SwrContext*` (GC
//   external object, Class-A finalizer `swr_free`; explicit idempotent
//   `close()`), built with the modern `swr_alloc_set_opts2` +
//   `swr_init` sequence (libswresample 5+; the removed
//   `swr_alloc_set_opts` is never used), mirroring rust-ffmpeg's
//   `software::resampling` safe layer.
//
// Frames are borrowed/returned as `@AvUtil.Frame` via the AvUtil
// cross-package contract (`mbt_avutil_frame_ptr` unwraps the input in
// glue; output frames are allocated raw with
// `mbt_avutil_frame_new_raw` and adopted with `mbt_avutil_wrap_frame`).
// Until AvUtil gains channel-layout/buffer allocation setters,
// `prepare_audio_frame` attaches a `UInt64` channel mask and allocates
// zero-filled sample buffers on a caller-owned frame (lift request:
// move to AvUtil with the AvCodec milestone).
//
// Channel layouts cross the boundary as `UInt64` masks
// (`AV_CH_LAYOUT_*` values, see the constants below); sample formats
// as `Int32` `AV_SAMPLE_FMT_*` values.

///|
/// `LIBSWRESAMPLE_VERSION_INT` of the linked libswresample.
extern "C" fn swresample_version() -> UInt32 = "swresample_version"

///|
/// `swresample_configuration()` (libswresample-owned string, copied out
/// in C).
extern "C" fn mbt_swresample_configuration_bytes() -> Bytes = "mbt_swresample_configuration_bytes"

///|
/// Major version component of `LIBSWRESAMPLE_VERSION_INT`.
pub fn version_major() -> UInt32 {
  (swresample_version() >> 16) & 0xFFU
}

///|
/// Minor version component of `LIBSWRESAMPLE_VERSION_INT`.
pub fn version_minor() -> UInt32 {
  (swresample_version() >> 8) & 0xFFU
}

///|
/// Micro version component of `LIBSWRESAMPLE_VERSION_INT`.
pub fn version_micro() -> UInt32 {
  swresample_version() & 0xFFU
}

///|
/// The `--prefix`/configure string libswresample was built with, as
/// UTF-8 bytes (decode with `@utf8.decode_lossy` or use
/// `configuration_string`).
pub fn configuration() -> Bytes {
  mbt_swresample_configuration_bytes()
}

///|
/// `configuration()` decoded as a MoonBit `String`.
pub fn configuration_string() -> String {
  @utf8.decode_lossy(configuration())
}

///|
/// `error_message` passthrough (av_strerror lives in libavutil; the
/// implementation is shared via AvUtil/FfmpegRuntime).
pub fn error_message(code : Int32) -> String {
  @AvUtil.error_message(code)
}

///|
/// `AV_SAMPLE_FMT_NONE` (`-1`): no sample format set. Invalid as a
/// conversion parameter.
pub const SAMPLE_FMT_NONE : Int32 = -1

///|
/// `AV_SAMPLE_FMT_U8`: unsigned 8-bit samples.
pub const SAMPLE_FMT_U8 : Int32 = 0

///|
/// `AV_SAMPLE_FMT_S16`: signed 16-bit samples.
pub const SAMPLE_FMT_S16 : Int32 = 1

///|
/// `AV_SAMPLE_FMT_S32`: signed 32-bit samples.
pub const SAMPLE_FMT_S32 : Int32 = 2

///|
/// `AV_SAMPLE_FMT_FLT`: 32-bit float samples.
pub const SAMPLE_FMT_FLT : Int32 = 3

///|
/// `AV_SAMPLE_FMT_FLTP`: planar 32-bit float samples.
pub const SAMPLE_FMT_FLTP : Int32 = 8

///|
/// `AV_CH_LAYOUT_MONO` channel mask (`AV_CH_FRONT_CENTER`, one bit).
pub const CHANNEL_LAYOUT_MONO : UInt64 = 4UL

///|
/// `AV_CH_LAYOUT_STEREO` channel mask (`AV_CH_FRONT_LEFT|AV_CH_FRONT_RIGHT`).
pub const CHANNEL_LAYOUT_STEREO : UInt64 = 3UL

///|
/// Conversion parameters for `open`: input/output channel-layout masks
/// (`UInt64`, e.g. `CHANNEL_LAYOUT_MONO`), sample formats (`Int32`,
/// `SAMPLE_FMT_*`) and sample rates in Hz.
pub struct Params {
  in_layout : UInt64
  in_fmt : Int32
  in_rate : Int32
  out_layout : UInt64
  out_fmt : Int32
  out_rate : Int32
}

///|
/// Build conversion parameters (see the struct fields).
pub fn Params::new(
  in_layout : UInt64,
  in_fmt : Int32,
  in_rate : Int32,
  out_layout : UInt64,
  out_fmt : Int32,
  out_rate : Int32,
) -> Params {
  { in_layout, in_fmt, in_rate, out_layout, out_fmt, out_rate, }
}

///|
/// GC-tracked handle owning a `SwrContext*`. Not `#external`: the
/// value is a MoonBit external-object payload and `#external` would
/// suppress the decref that runs the `swr_free` finalizer.
pub type Context

///|
/// FFI stand-in for a nullable handle. `Option` of a GC type has no C
/// ABI, so C returns NULL or the wrapped handle as this `#external`
/// type and `adopt_context` turns it into `Context?`.
#external
priv type NullableContext

///|
#borrow(p)
extern "C" fn mbt_swresample_is_null(p : NullableContext) -> Int32 = "mbt_swresample_is_null"

///|
/// Reinterpret a non-NULL nullable handle as the owned GC handle type
/// (same pointer; the C side already wrapped it as an external object).
#borrow(p)
extern "C" fn mbt_swresample_assume_context(p : NullableContext) -> Context = "mbt_swresample_assume_context"

///|
/// Adopt a nullable C result; `None` iff the C pointer was NULL.
fn adopt_context(p : NullableContext) -> Context? {
  if mbt_swresample_is_null(p) != 0 {
    None
  } else {
    Some(mbt_swresample_assume_context(p))
  }
}

///|
/// `swr_alloc_set_opts2` + `swr_init` shim (see glue.c). `errbuf` is a
/// 1-element FixedArray used as the AVERROR out-channel.
#borrow(errbuf)
extern "C" fn mbt_swresample_open(
  in_layout : UInt64,
  in_fmt : Int32,
  in_rate : Int32,
  out_layout : UInt64,
  out_fmt : Int32,
  out_rate : Int32,
  errbuf : FixedArray[Int32],
) -> NullableContext = "mbt_swresample_open"

///|
/// Explicitly free the context (idempotent). The GC finalizer frees it
/// on drop if this is never called.
#borrow(ctx)
extern "C" fn mbt_swresample_close(ctx : Context) -> Unit = "mbt_swresample_close"

///|
#borrow(ctx)
extern "C" fn mbt_swresample_get_delay(ctx : Context, base : Int64) -> Int64 = "mbt_swresample_get_delay"

///|
#borrow(ctx)
extern "C" fn mbt_swresample_get_out_samples(
  ctx : Context,
  in_samples : Int32,
) -> Int32 = "mbt_swresample_get_out_samples"

///|
/// AvUtil frame contract (AvUtil/glue.c): `1` iff the raw pointer is
/// NULL. Redeclared here so the adopt below mirrors AvUtil's own.
extern "C" fn mbt_avutil_frame_is_null(p : @AvUtil.FrameRawPtr) -> Int32 = "mbt_avutil_frame_is_null"

///|
/// AvUtil frame contract: wrap an owned raw `AVFrame*` as an
/// `@AvUtil.Frame` (finalizer takes ownership).
extern "C" fn mbt_avutil_wrap_frame(p : @AvUtil.FrameRawPtr) -> @AvUtil.Frame = "mbt_avutil_wrap_frame"

///|
/// Adopt a raw `AVFrame*` result: `None` iff NULL, else the owning
/// `@AvUtil.Frame` (ownership taken, per `mbt_avutil_wrap_frame`).
fn adopt_raw_frame(p : @AvUtil.FrameRawPtr) -> @AvUtil.Frame? {
  if mbt_avutil_frame_is_null(p) != 0 {
    None
  } else {
    Some(mbt_avutil_wrap_frame(p))
  }
}

///|
#borrow(ctx, src, errbuf)
extern "C" fn mbt_swresample_convert(
  ctx : Context,
  src : @AvUtil.Frame,
  errbuf : FixedArray[Int32],
) -> @AvUtil.FrameRawPtr = "mbt_swresample_convert"

///|
#borrow(ctx, errbuf)
extern "C" fn mbt_swresample_flush(
  ctx : Context,
  errbuf : FixedArray[Int32],
) -> @AvUtil.FrameRawPtr = "mbt_swresample_flush"

///|
#borrow(frame)
extern "C" fn mbt_swresample_prepare_audio_frame(
  frame : @AvUtil.Frame,
  layout_mask : UInt64,
) -> Int32 = "mbt_swresample_prepare_audio_frame"

///|
/// Create a resampling context from `params`
/// (`swr_alloc_set_opts2` + `swr_init`). Raises `FFmpegError` on
/// invalid parameters (`EINVAL`, without touching libswresample) or on
/// a libav failure; the returned handle owns the context (finalizer
/// calls `swr_free` on drop).
pub fn open(params : Params) -> Context raise @FfmpegRuntime.FFmpegError {
  if params.in_layout == 0UL ||
    params.out_layout == 0UL ||
    params.in_fmt < 0 ||
    params.out_fmt < 0 ||
    params.in_rate <= 0 ||
    params.out_rate <= 0 {
    raise @FfmpegRuntime.FFmpegError(
      code=-22,
      message=@FfmpegRuntime.error_message(-22),
    )
  }
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  match
    adopt_context(
      mbt_swresample_open(
        params.in_layout,
        params.in_fmt,
        params.in_rate,
        params.out_layout,
        params.out_fmt,
        params.out_rate,
        errbuf,
      ),
    ) {
    Some(ctx) => ctx
    None => {
      let code = if errbuf[0] == 0 { -12 } else { errbuf[0] }
      raise @FfmpegRuntime.FFmpegError(
        code~,
        message=@FfmpegRuntime.error_message(code),
      )
    }
  }
}

///|
/// Explicit, idempotent close; see the type doc. After `close`,
/// `convert`/`flush`/`get_out_samples` raise `FFmpegError(EINVAL)`
/// and `get_delay` reads 0.
pub fn Context::close(self : Context) -> Unit {
  mbt_swresample_close(self)
}

///|
/// Convert one input frame (`swr_convert_frame`): the output frame is
/// freshly allocated at the context's output parameters, sized by the
/// `swr_get_out_samples` upper bound for the input. `src` is borrowed
/// (its channel layout/format/sample rate must match the context's
/// input parameters, or libswresample fails with
/// `AVERROR_INPUT_CHANGED`). Returns `None` when the resampler
/// buffered all input samples without producing output yet (feed more
/// input, or see `flush`); raises `FFmpegError` on libav failure
/// (including use after `close`).
pub fn Context::convert(
  self : Context,
  src : @AvUtil.Frame,
) -> @AvUtil.Frame? raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  match adopt_raw_frame(mbt_swresample_convert(self, src, errbuf)) {
    Some(frame) => Some(frame)
    None => {
      if errbuf[0] < 0 {
        raise @FfmpegRuntime.FFmpegError(
          code=errbuf[0],
          message=@FfmpegRuntime.error_message(errbuf[0]),
        )
      }
      None
    }
  }
}

///|
/// EOF path: drain samples buffered inside the resampler
/// (`swr_convert_frame` with a NULL input). Call repeatedly after the
/// last input frame until it returns `None` (stream exhausted); each
/// `Some` frame holds the next chunk at the output parameters. Raises
/// `FFmpegError` on libav failure (including use after `close`).
pub fn Context::flush(
  self : Context,
) -> @AvUtil.Frame? raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  match adopt_raw_frame(mbt_swresample_flush(self, errbuf)) {
    Some(frame) => Some(frame)
    None => {
      if errbuf[0] < 0 {
        raise @FfmpegRuntime.FFmpegError(
          code=errbuf[0],
          message=@FfmpegRuntime.error_message(errbuf[0]),
        )
      }
      None
    }
  }
}

///|
/// Delay the next input sample will experience, in `1/base` units
/// (`swr_get_delay`): pass the input rate for input samples, the
/// output rate for output samples, or 1 for seconds. `0` on a fresh
/// or closed context.
pub fn Context::get_delay(self : Context, base : Int64) -> Int64 {
  mbt_swresample_get_delay(self, base)
}

///|
/// Upper bound on the samples the next `convert` will output for
/// `in_samples` input samples (`swr_get_out_samples`) — the rescale
/// estimate used to size output buffers. Raises `FFmpegError` on a
/// closed context. The bound is invalidated by any intervening
/// `convert`/`flush` call.
pub fn Context::get_out_samples(
  self : Context,
  in_samples : Int32,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  let bound = mbt_swresample_get_out_samples(self, in_samples)
  if bound < 0 {
    raise @FfmpegRuntime.FFmpegError(
      code=bound,
      message=@FfmpegRuntime.error_message(bound),
    )
  }
  bound
}

///|
/// Alias for `get_out_samples` (the output-size estimate for
/// `in_samples` input samples).
pub fn Context::estimate_out_samples(
  self : Context,
  in_samples : Int32,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  self.get_out_samples(in_samples)
}

///|
/// Attach `layout_mask` (a `UInt64` AVChannelLayout mask such as
/// `CHANNEL_LAYOUT_MONO`) to `frame` and allocate its sample buffers,
/// zero-filled (silence). Set `nb_samples`/`format`/`sample_rate` on
/// the frame first (AvUtil setters); re-preparing a frame that already
/// has buffers replaces them. Raises `FFmpegError` on a closed frame
/// or a libav failure.
///
/// Lift note: AvUtil deliberately has no channel-layout setter or
/// `av_frame_get_buffer` yet (it lands with the AvCodec milestone);
/// this helper fills that gap for resampling callers until then.
pub fn prepare_audio_frame(
  frame : @AvUtil.Frame,
  layout_mask : UInt64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let rc = mbt_swresample_prepare_audio_frame(frame, layout_mask)
  if rc < 0 {
    raise @FfmpegRuntime.FFmpegError(
      code=rc,
      message=@FfmpegRuntime.error_message(rc),
    )
  }
}
