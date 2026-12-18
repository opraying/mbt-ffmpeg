///|
// port-status: accepted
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
// Frames are borrowed as `@AvUtil.Frame` (`convert` / `convert_frame` /
// `flush`). Plane data crosses via AvUtil's `Bytes` accessors — no raw
// pointers in the public API. Callers that do not want to construct
// `AVFrame`s can use `convert_bytes` for packed (or concatenated-planar)
// PCM.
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

// ---------------------------------------------------------------------
// Sample formats (`enum AVSampleFormat` in libavutil/samplefmt.h).
// Values are ABI-stable; planar variants sit immediately after the
// packed U8/S16/S32/FLT/DBL block, then S64/S64P.
// ---------------------------------------------------------------------

///|
/// `AV_SAMPLE_FMT_NONE` (`-1`): no sample format set. Invalid as a
/// conversion parameter.
pub const SAMPLE_FMT_NONE : Int32 = -1

///|
/// `AV_SAMPLE_FMT_U8`: unsigned 8-bit packed samples.
pub const SAMPLE_FMT_U8 : Int32 = 0

///|
/// `AV_SAMPLE_FMT_S16`: signed 16-bit packed samples.
pub const SAMPLE_FMT_S16 : Int32 = 1

///|
/// `AV_SAMPLE_FMT_S32`: signed 32-bit packed samples.
pub const SAMPLE_FMT_S32 : Int32 = 2

///|
/// `AV_SAMPLE_FMT_FLT`: 32-bit float packed samples.
pub const SAMPLE_FMT_FLT : Int32 = 3

///|
/// `AV_SAMPLE_FMT_DBL`: 64-bit double packed samples.
pub const SAMPLE_FMT_DBL : Int32 = 4

///|
/// `AV_SAMPLE_FMT_U8P`: unsigned 8-bit planar samples.
pub const SAMPLE_FMT_U8P : Int32 = 5

///|
/// `AV_SAMPLE_FMT_S16P`: signed 16-bit planar samples.
pub const SAMPLE_FMT_S16P : Int32 = 6

///|
/// `AV_SAMPLE_FMT_S32P`: signed 32-bit planar samples.
pub const SAMPLE_FMT_S32P : Int32 = 7

///|
/// `AV_SAMPLE_FMT_FLTP`: planar 32-bit float samples.
pub const SAMPLE_FMT_FLTP : Int32 = 8

///|
/// `AV_SAMPLE_FMT_DBLP`: planar 64-bit double samples.
pub const SAMPLE_FMT_DBLP : Int32 = 9

///|
/// `AV_SAMPLE_FMT_S64`: signed 64-bit packed samples.
pub const SAMPLE_FMT_S64 : Int32 = 10

///|
/// `AV_SAMPLE_FMT_S64P`: signed 64-bit planar samples.
pub const SAMPLE_FMT_S64P : Int32 = 11

///|
/// `AV_SAMPLE_FMT_NB`: number of sample formats (not a valid format).
pub const SAMPLE_FMT_NB : Int32 = 12

// ---------------------------------------------------------------------
// Channel masks (`AV_CH_*` / `AV_CH_LAYOUT_*` in channel_layout.h).
// Native-order layouts: one bit per `AVChannel` (FRONT_LEFT = bit 0).
// ---------------------------------------------------------------------

///|
/// `AV_CH_FRONT_LEFT` (`1 << 0`).
pub const CH_FRONT_LEFT : UInt64 = 1UL

///|
/// `AV_CH_FRONT_RIGHT` (`1 << 1`).
pub const CH_FRONT_RIGHT : UInt64 = 2UL

///|
/// `AV_CH_FRONT_CENTER` (`1 << 2`).
pub const CH_FRONT_CENTER : UInt64 = 4UL

///|
/// `AV_CH_LOW_FREQUENCY` (`1 << 3`).
pub const CH_LOW_FREQUENCY : UInt64 = 8UL

///|
/// `AV_CH_BACK_LEFT` (`1 << 4`).
pub const CH_BACK_LEFT : UInt64 = 16UL

///|
/// `AV_CH_BACK_RIGHT` (`1 << 5`).
pub const CH_BACK_RIGHT : UInt64 = 32UL

///|
/// `AV_CH_FRONT_LEFT_OF_CENTER` (`1 << 6`).
pub const CH_FRONT_LEFT_OF_CENTER : UInt64 = 64UL

///|
/// `AV_CH_FRONT_RIGHT_OF_CENTER` (`1 << 7`).
pub const CH_FRONT_RIGHT_OF_CENTER : UInt64 = 128UL

///|
/// `AV_CH_BACK_CENTER` (`1 << 8`).
pub const CH_BACK_CENTER : UInt64 = 256UL

///|
/// `AV_CH_SIDE_LEFT` (`1 << 9`).
pub const CH_SIDE_LEFT : UInt64 = 512UL

///|
/// `AV_CH_SIDE_RIGHT` (`1 << 10`).
pub const CH_SIDE_RIGHT : UInt64 = 1024UL

///|
/// `AV_CH_LAYOUT_MONO` (`AV_CH_FRONT_CENTER`).
pub const CHANNEL_LAYOUT_MONO : UInt64 = 4UL

///|
/// `AV_CH_LAYOUT_STEREO` (`FRONT_LEFT|FRONT_RIGHT`).
pub const CHANNEL_LAYOUT_STEREO : UInt64 = 3UL

///|
/// `AV_CH_LAYOUT_2POINT1` (stereo + LFE).
pub const CHANNEL_LAYOUT_2POINT1 : UInt64 = 11UL

///|
/// `AV_CH_LAYOUT_2_1` (stereo + back center).
pub const CHANNEL_LAYOUT_2_1 : UInt64 = 259UL

///|
/// `AV_CH_LAYOUT_SURROUND` (stereo + front center).
pub const CHANNEL_LAYOUT_SURROUND : UInt64 = 7UL

///|
/// `AV_CH_LAYOUT_3POINT1` (surround + LFE).
pub const CHANNEL_LAYOUT_3POINT1 : UInt64 = 15UL

///|
/// `AV_CH_LAYOUT_4POINT0` (surround + back center).
pub const CHANNEL_LAYOUT_4POINT0 : UInt64 = 263UL

///|
/// `AV_CH_LAYOUT_4POINT1` (4.0 + LFE).
pub const CHANNEL_LAYOUT_4POINT1 : UInt64 = 271UL

///|
/// `AV_CH_LAYOUT_2_2` (stereo + side L/R).
pub const CHANNEL_LAYOUT_2_2 : UInt64 = 1539UL

///|
/// `AV_CH_LAYOUT_QUAD` (stereo + back L/R).
pub const CHANNEL_LAYOUT_QUAD : UInt64 = 51UL

///|
/// `AV_CH_LAYOUT_5POINT0` (surround + side L/R).
pub const CHANNEL_LAYOUT_5POINT0 : UInt64 = 1543UL

///|
/// `AV_CH_LAYOUT_5POINT1` (5.0 + LFE).
pub const CHANNEL_LAYOUT_5POINT1 : UInt64 = 1551UL

///|
/// `AV_CH_LAYOUT_5POINT0_BACK` (surround + back L/R).
pub const CHANNEL_LAYOUT_5POINT0_BACK : UInt64 = 55UL

///|
/// `AV_CH_LAYOUT_5POINT1_BACK` (5.0-back + LFE).
pub const CHANNEL_LAYOUT_5POINT1_BACK : UInt64 = 63UL

///|
/// `AV_CH_LAYOUT_6POINT0` (5.0 + back center).
pub const CHANNEL_LAYOUT_6POINT0 : UInt64 = 1799UL

///|
/// `AV_CH_LAYOUT_6POINT1` (5.1 + back center).
pub const CHANNEL_LAYOUT_6POINT1 : UInt64 = 1807UL

///|
/// `AV_CH_LAYOUT_7POINT0` (5.0 + back L/R).
pub const CHANNEL_LAYOUT_7POINT0 : UInt64 = 1591UL

///|
/// `AV_CH_LAYOUT_7POINT1` (5.1 + back L/R).
pub const CHANNEL_LAYOUT_7POINT1 : UInt64 = 1599UL

///|
/// `AV_CH_LAYOUT_STEREO_DOWNMIX` (`STEREO_LEFT|STEREO_RIGHT`).
pub const CHANNEL_LAYOUT_STEREO_DOWNMIX : UInt64 = 1610612736UL

///|
/// Whether `fmt` is a planar `AV_SAMPLE_FMT_*` (one plane per channel).
pub fn sample_fmt_is_planar(fmt : Int32) -> Bool {
  fmt == SAMPLE_FMT_U8P ||
  fmt == SAMPLE_FMT_S16P ||
  fmt == SAMPLE_FMT_S32P ||
  fmt == SAMPLE_FMT_FLTP ||
  fmt == SAMPLE_FMT_DBLP ||
  fmt == SAMPLE_FMT_S64P
}

///|
/// Bytes per sample of one channel (`av_get_bytes_per_sample`). `0` for
/// `SAMPLE_FMT_NONE` / unknown.
pub fn sample_fmt_bytes_per_sample(fmt : Int32) -> Int32 {
  if fmt == SAMPLE_FMT_U8 || fmt == SAMPLE_FMT_U8P {
    1
  } else if fmt == SAMPLE_FMT_S16 || fmt == SAMPLE_FMT_S16P {
    2
  } else if fmt == SAMPLE_FMT_S32 ||
    fmt == SAMPLE_FMT_FLT ||
    fmt == SAMPLE_FMT_S32P ||
    fmt == SAMPLE_FMT_FLTP {
    4
  } else if fmt == SAMPLE_FMT_DBL ||
    fmt == SAMPLE_FMT_DBLP ||
    fmt == SAMPLE_FMT_S64 ||
    fmt == SAMPLE_FMT_S64P {
    8
  } else {
    0
  }
}

///|
/// Packed (interleaved) alternative of `fmt`, or `SAMPLE_FMT_NONE`.
pub fn sample_fmt_packed(fmt : Int32) -> Int32 {
  if fmt == SAMPLE_FMT_U8P {
    SAMPLE_FMT_U8
  } else if fmt == SAMPLE_FMT_S16P {
    SAMPLE_FMT_S16
  } else if fmt == SAMPLE_FMT_S32P {
    SAMPLE_FMT_S32
  } else if fmt == SAMPLE_FMT_FLTP {
    SAMPLE_FMT_FLT
  } else if fmt == SAMPLE_FMT_DBLP {
    SAMPLE_FMT_DBL
  } else if fmt == SAMPLE_FMT_S64P {
    SAMPLE_FMT_S64
  } else if fmt >= SAMPLE_FMT_U8 && fmt < SAMPLE_FMT_NB {
    fmt
  } else {
    SAMPLE_FMT_NONE
  }
}

///|
/// Planar alternative of `fmt`, or `SAMPLE_FMT_NONE`.
pub fn sample_fmt_planar(fmt : Int32) -> Int32 {
  if fmt == SAMPLE_FMT_U8 {
    SAMPLE_FMT_U8P
  } else if fmt == SAMPLE_FMT_S16 {
    SAMPLE_FMT_S16P
  } else if fmt == SAMPLE_FMT_S32 {
    SAMPLE_FMT_S32P
  } else if fmt == SAMPLE_FMT_FLT {
    SAMPLE_FMT_FLTP
  } else if fmt == SAMPLE_FMT_DBL {
    SAMPLE_FMT_DBLP
  } else if fmt == SAMPLE_FMT_S64 {
    SAMPLE_FMT_S64P
  } else if sample_fmt_is_planar(fmt) {
    fmt
  } else {
    SAMPLE_FMT_NONE
  }
}

///|
/// Short libav name of `fmt` (`"s16"`, `"fltp"`, …), or `"none"`.
pub fn sample_fmt_name(fmt : Int32) -> String {
  if fmt == SAMPLE_FMT_U8 {
    "u8"
  } else if fmt == SAMPLE_FMT_S16 {
    "s16"
  } else if fmt == SAMPLE_FMT_S32 {
    "s32"
  } else if fmt == SAMPLE_FMT_FLT {
    "flt"
  } else if fmt == SAMPLE_FMT_DBL {
    "dbl"
  } else if fmt == SAMPLE_FMT_U8P {
    "u8p"
  } else if fmt == SAMPLE_FMT_S16P {
    "s16p"
  } else if fmt == SAMPLE_FMT_S32P {
    "s32p"
  } else if fmt == SAMPLE_FMT_FLTP {
    "fltp"
  } else if fmt == SAMPLE_FMT_DBLP {
    "dblp"
  } else if fmt == SAMPLE_FMT_S64 {
    "s64"
  } else if fmt == SAMPLE_FMT_S64P {
    "s64p"
  } else {
    "none"
  }
}

///|
/// Channel count of a native-order layout mask (`popcount` of the bits).
pub fn channel_layout_nb_channels(mask : UInt64) -> Int32 {
  mask.popcnt()
}

///|
/// Byte length of an unaligned PCM buffer (`align = 1`):
/// `bytes_per_sample * nb_samples * nb_channels`. Same total for packed
/// and planar (planar stores that many bytes split across planes). `0`
/// when any argument is invalid.
pub fn pcm_buffer_size(
  fmt : Int32,
  nb_samples : Int32,
  nb_channels : Int32,
) -> Int32 {
  let bps = sample_fmt_bytes_per_sample(fmt)
  if bps <= 0 || nb_samples < 0 || nb_channels <= 0 {
    0
  } else {
    bps * nb_samples * nb_channels
  }
}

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
fn params_are_valid(params : Params) -> Bool {
  params.in_layout != 0UL &&
  params.out_layout != 0UL &&
  params.in_fmt >= 0 &&
  params.out_fmt >= 0 &&
  params.in_fmt < SAMPLE_FMT_NB &&
  params.out_fmt < SAMPLE_FMT_NB &&
  params.in_rate > 0 &&
  params.out_rate > 0
}

///|
/// Create a resampling context from `params`
/// (`swr_alloc_set_opts2` + `swr_init`). Alias of `Context::open`.
pub fn open(params : Params) -> Context raise @FfmpegRuntime.FFmpegError {
  Context::open(params)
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
/// Allocate a silent audio frame: set `nb_samples` / `format` /
/// `sample_rate`, attach `layout`, and fill with
/// `av_samples_set_silence` via `prepare_audio_frame`.
pub fn alloc_audio_frame(
  nb_samples : Int32,
  sample_fmt : Int32,
  sample_rate : Int32,
  layout : UInt64,
) -> @AvUtil.Frame raise @FfmpegRuntime.FFmpegError {
  let frame = @AvUtil.Frame::new()
  frame.set_nb_samples(nb_samples)
  frame.set_format(sample_fmt)
  frame.set_sample_rate(sample_rate)
  prepare_audio_frame(frame, layout)
  frame
}
