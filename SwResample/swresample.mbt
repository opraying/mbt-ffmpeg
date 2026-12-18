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
