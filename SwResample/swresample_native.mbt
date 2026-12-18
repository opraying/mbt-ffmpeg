///|
// Native backend for opraying/ffmpeg/SwResample (libswresample C glue).

///|
extern "C" fn swresample_version() -> UInt32 = "swresample_version"

///|
extern "C" fn mbt_swresample_configuration_bytes() -> Bytes = "mbt_swresample_configuration_bytes"

///|
pub fn configuration() -> Bytes {
  mbt_swresample_configuration_bytes()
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
extern "C" fn mbt_swresample_is_initialized(ctx : Context) -> Int32 = "mbt_swresample_is_initialized"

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
#external
priv type RawFramePtr

///|
#borrow(p)
extern "C" fn mbt_avutil_frame_is_null(p : RawFramePtr) -> Int32 = "mbt_avutil_frame_is_null"

///|
/// AvUtil frame contract: wrap an owned raw `AVFrame*` as an
/// `@AvUtil.Frame` (finalizer takes ownership).
extern "C" fn mbt_avutil_wrap_frame(p : RawFramePtr) -> @AvUtil.Frame = "mbt_avutil_wrap_frame"

///|
/// Adopt a raw `AVFrame*` result: `None` iff NULL, else the owning
/// `@AvUtil.Frame` (ownership taken, per `mbt_avutil_wrap_frame`).
fn adopt_raw_frame(p : RawFramePtr) -> @AvUtil.Frame? {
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
) -> RawFramePtr = "mbt_swresample_convert"

///|
#borrow(ctx, src, dst)
extern "C" fn mbt_swresample_convert_frame(
  ctx : Context,
  src : @AvUtil.Frame,
  dst : @AvUtil.Frame,
) -> Int32 = "mbt_swresample_convert_frame"

///|
#borrow(ctx, dst)
extern "C" fn mbt_swresample_flush_frame(
  ctx : Context,
  dst : @AvUtil.Frame,
) -> Int32 = "mbt_swresample_flush_frame"

///|
#borrow(ctx, src, errbuf)
extern "C" fn mbt_swresample_convert_bytes(
  ctx : Context,
  src : Bytes,
  in_samples : Int32,
  errbuf : FixedArray[Int32],
) -> Bytes = "mbt_swresample_convert_bytes"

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
pub fn Context::open(
  params : Params,
) -> Context raise @FfmpegRuntime.FFmpegError {
  if !params_are_valid(params) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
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
      let code = if errbuf[0] == 0 {
        @FfmpegRuntime.averror_enomem()
      } else {
        errbuf[0]
      }
      raise @FfmpegRuntime.FFmpegError(
        code~,
        message=@FfmpegRuntime.error_message(code),
      )
    }
  }
}

///|
/// Explicit, idempotent close; see the type doc. After `close`,
/// `convert`/`flush`/`get_out_samples` raise `FFmpegError(EINVAL)`,
/// `is_initialized` is false, and `get_delay` reads 0.
pub fn Context::close(self : Context) -> Unit {
  mbt_swresample_close(self)
}

///|
/// Whether the underlying `SwrContext` is initialized (`swr_is_initialized`).
/// False after `close`.
pub fn Context::is_initialized(self : Context) -> Bool {
  mbt_swresample_is_initialized(self) != 0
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
/// Convert `src` into caller-owned `dst` (`swr_convert_frame`). If `dst`
/// has no buffers yet, glue sets layout/format/rate from this context
/// and allocates with `av_frame_get_buffer` sized by
/// `swr_get_out_samples`. After success, `dst.nb_samples()` is the
/// number of samples actually written (`0` if everything was buffered).
pub fn Context::convert_frame(
  self : Context,
  src : @AvUtil.Frame,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_swresample_convert_frame(self, src, dst))
}

///|
/// Drain samples buffered inside the resampler into `out`
/// (`swr_convert_frame` with a NULL input). Call repeatedly after the
/// last input frame until `out.nb_samples()` is 0. Raises `FFmpegError`
/// on libav failure (including use after `close`).
pub fn Context::flush(
  self : Context,
  out : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_swresample_flush_frame(self, out))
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
/// Convert interleaved (packed) or concatenated-planar PCM in `src`
/// (`swr_convert`). `in_samples` is the number of samples per channel;
/// pass `0` with empty `src` to drain the resampler delay. The returned
/// `Bytes` is sized with `av_samples_get_buffer_size` (never
/// `linesize * nb_samples`). Raises `FFmpegError` on a closed context
/// or a libav failure.
pub fn Context::convert_bytes(
  self : Context,
  src : Bytes,
  in_samples : Int32,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  if in_samples < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  let out = mbt_swresample_convert_bytes(self, src, in_samples, errbuf)
  if errbuf[0] < 0 {
    raise @FfmpegRuntime.FFmpegError(
      code=errbuf[0],
      message=@FfmpegRuntime.error_message(errbuf[0]),
    )
  }
  out
}

///|
/// Attach `layout_mask` (a `UInt64` AVChannelLayout mask such as
/// `CHANNEL_LAYOUT_MONO`) to `frame` and allocate its sample buffers
/// with `av_frame_get_buffer`, then silence them with
/// `av_samples_set_silence` (never `linesize * nb_samples`, which
/// overruns packed audio). Set `nb_samples`/`format`/`sample_rate` on
/// the frame first (AvUtil setters); re-preparing a frame that already
/// has buffers replaces them. Raises `FFmpegError` on a closed frame
/// or a libav failure.
pub fn prepare_audio_frame(
  frame : @AvUtil.Frame,
  layout_mask : UInt64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_swresample_prepare_audio_frame(frame, layout_mask))
}
