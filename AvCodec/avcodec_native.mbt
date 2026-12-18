///|
// port-status: accepted
//
// libavcodec (`opraying/ffmpeg/AvCodec`) — decode + encode milestone.
//
// Borrowed `Codec` handles (never freed), owning `CodecContext`
// (typestate-lite: allocated with a codec, then explicitly `open`ed;
// send/receive before open raise EINVAL), owning `Packet`, owning
// `CodecParameters`, owning `BitstreamFilter` (`AVBSFContext`), the
// `avcodec_send_packet` / `avcodec_receive_frame` decode loop, and the
// `avcodec_send_frame` / `avcodec_receive_packet` encode loop.

///|
/// `LIBAVCODEC_VERSION_INT` of the linked libavcodec.
extern "C" fn avcodec_version() -> UInt32 = "avcodec_version"

///|
/// `avcodec_get_name(codec_id)` copied out in C (libav-owned string).
extern "C" fn mbt_avcodec_name_bytes(codec_id : Int32) -> Bytes = "mbt_avcodec_name_bytes"

///|
/// Existence probe for `avcodec_find_decoder_by_name`:
/// `1` found, `0` not found, `< 0` conversion error (e.g. interior NUL).
#borrow(name)
extern "C" fn mbt_avcodec_find_decoder_by_name(name : Bytes) -> Int32 = "mbt_avcodec_find_decoder_by_name"

///|
/// Canonical FFmpeg name for a codec id (e.g. `"aac"`, `"h264"`), or
/// `"unknown"`-style text for unregistered ids per libavcodec.
pub fn codec_name(codec_id : Int32) -> String {
  @utf8.decode_lossy(mbt_avcodec_name_bytes(codec_id))
}

///|
/// Whether a decoder is registered under `name` (UTF-8 bytes).
pub fn decoder_exists(name : Bytes) -> Bool {
  mbt_avcodec_find_decoder_by_name(name) == 1
}

///|
#borrow(name)
extern "C" fn mbt_avcodec_find_encoder_by_name(name : Bytes) -> Int32 = "mbt_avcodec_find_encoder_by_name"

///|
/// Whether an encoder is registered under `name` (UTF-8 bytes).
pub fn encoder_exists(name : Bytes) -> Bool {
  mbt_avcodec_find_encoder_by_name(name) == 1
}

// ------------------------------------------------------------------
// Codec: borrowed const AVCodec* (external object, no-op finalizer)
// ------------------------------------------------------------------

///|
/// GC-tracked handle wrapping a borrowed `const AVCodec*`. Codecs are
/// owned by libavcodec (static registration): this handle NEVER frees
/// the codec (its C finalizer is a deliberate no-op) and there is
/// intentionally no `close()`. Not `#external`: the value is a MoonBit
/// external-object payload (see AvFormat ownership rules).
pub type Codec

///|
/// FFI stand-in for a nullable codec result; adopted by
/// `adopt_codec` (`None` iff the C pointer was NULL).
#external
priv type NullableCodec

///|
#borrow(p)
extern "C" fn mbt_avcodec_codec_is_null(p : NullableCodec) -> Int32 = "mbt_avcodec_codec_is_null"

///|
#borrow(p)
extern "C" fn mbt_avcodec_assume_codec(p : NullableCodec) -> Codec = "mbt_avcodec_assume_codec"

///|
fn adopt_codec(p : NullableCodec) -> Codec? {
  if mbt_avcodec_codec_is_null(p) != 0 {
    None
  } else {
    Some(mbt_avcodec_assume_codec(p))
  }
}

///|
#borrow(codec)
extern "C" fn mbt_avcodec_codec_name(codec : Codec) -> Bytes = "mbt_avcodec_codec_name"

///|
#borrow(codec)
extern "C" fn mbt_avcodec_codec_id(codec : Codec) -> Int32 = "mbt_avcodec_codec_id"

///|
/// `avcodec_find_decoder(codec_id)`: the registered decoder for a
/// codec id, or `None` when no decoder is registered for it.
pub fn find_decoder(codec_id : Int32) -> Codec? {
  adopt_codec(mbt_avcodec_find_decoder(codec_id))
}

///|
extern "C" fn mbt_avcodec_find_decoder(codec_id : Int32) -> NullableCodec = "mbt_avcodec_find_decoder"

///|
/// `avcodec_find_decoder_by_name(name)`: the registered decoder named
/// `name` (UTF-8 bytes), or `None` when not found — including names
/// with an interior NUL, which cannot convert to a C string.
pub fn find_decoder_by_name(name : Bytes) -> Codec? {
  adopt_codec(mbt_avcodec_find_decoder_by_name_ptr(name))
}

///|
#borrow(name)
extern "C" fn mbt_avcodec_find_decoder_by_name_ptr(
  name : Bytes,
) -> NullableCodec = "mbt_avcodec_find_decoder_by_name_ptr"

///|
/// Short codec name (`"aac"`, `"pcm_s16le"`, ...), copied out of the
/// libav-owned descriptor.
pub fn Codec::name(self : Codec) -> String {
  @utf8.decode_lossy(mbt_avcodec_codec_name(self))
}

///|
/// Numeric `AVCodecID` of this codec (e.g. `AV_CODEC_ID_AAC`).
pub fn Codec::id(self : Codec) -> Int32 {
  mbt_avcodec_codec_id(self)
}

///|
#borrow(codec)
extern "C" fn mbt_avcodec_codec_type(codec : Codec) -> Int32 = "mbt_avcodec_codec_type"

///|
/// `AVMediaType` of this codec (`AVMEDIA_TYPE_AUDIO` / `_VIDEO` / ...).
pub fn Codec::codec_type(self : Codec) -> Int32 {
  mbt_avcodec_codec_type(self)
}

///|
extern "C" fn mbt_avcodec_find_encoder(codec_id : Int32) -> NullableCodec = "mbt_avcodec_find_encoder"

///|
/// `avcodec_find_encoder(codec_id)`: the registered encoder for a
/// codec id, or `None` when no encoder is registered for it.
pub fn find_encoder(codec_id : Int32) -> Codec? {
  adopt_codec(mbt_avcodec_find_encoder(codec_id))
}

///|
#borrow(name)
extern "C" fn mbt_avcodec_find_encoder_by_name_ptr(
  name : Bytes,
) -> NullableCodec = "mbt_avcodec_find_encoder_by_name_ptr"

///|
/// `avcodec_find_encoder_by_name(name)`: the registered encoder named
/// `name` (UTF-8 bytes), or `None` when not found — including names
/// with an interior NUL, which cannot convert to a C string.
pub fn find_encoder_by_name(name : Bytes) -> Codec? {
  adopt_codec(mbt_avcodec_find_encoder_by_name_ptr(name))
}

// ------------------------------------------------------------------
// CodecContext: owning AVCodecContext* + opened flag (typestate-lite)
// ------------------------------------------------------------------

///|
/// GC-tracked handle owning an `AVCodecContext*`. Lifecycle:
/// `CodecContext::new(codec)` (`avcodec_alloc_context3`, not opened)
/// → `open(codec)` / `open_decoder(ctx, codec)`
/// (`avcodec_open2`; raises `FFmpegError`) → `send_packet` /
/// `receive_frame` → `close()` (explicit, idempotent; the GC
/// finalizer calls `avcodec_free_context` on drop). Send/receive
/// before a successful open — and any use after `close()` — raise
/// `FFmpegError` with `AVERROR(EINVAL)` (the opened flag is tracked
/// in the C handle struct, so this fails cleanly instead of invoking
/// undefined libavcodec behavior). A closed context is dead:
/// allocate a new one rather than reopening.
pub type CodecContext

///|
/// FFI stand-in for a nullable context result.
#external
priv type NullableCodecContext

///|
#borrow(p)
extern "C" fn mbt_avcodec_context_is_null(p : NullableCodecContext) -> Int32 = "mbt_avcodec_context_is_null"

///|
#borrow(p)
extern "C" fn mbt_avcodec_assume_context(
  p : NullableCodecContext,
) -> CodecContext = "mbt_avcodec_assume_context"

///|
fn adopt_context(p : NullableCodecContext) -> CodecContext? {
  if mbt_avcodec_context_is_null(p) != 0 {
    None
  } else {
    Some(mbt_avcodec_assume_context(p))
  }
}

///|
#borrow(codec)
extern "C" fn mbt_avcodec_alloc_context(codec : Codec) -> NullableCodecContext = "mbt_avcodec_alloc_context"

///|
/// Allocate a decoder context for `codec`
/// (`avcodec_alloc_context3`). The context is NOT opened yet:
/// `send_packet`/`receive_frame` raise `FFmpegError(EINVAL)` until
/// `open`/`open_decoder` succeeds.
pub fn CodecContext::new(
  codec : Codec,
) -> CodecContext raise @FfmpegRuntime.FFmpegError {
  match adopt_context(mbt_avcodec_alloc_context(codec)) {
    Some(ctx) => ctx
    None => {
      // AVERROR(ENOMEM) on POSIX.
      let code = -12
      raise @FfmpegRuntime.FFmpegError(code~, message=error_message(code))
    }
  }
}

///|
#borrow(ctx, codec)
extern "C" fn mbt_avcodec_open_context(
  ctx : CodecContext,
  codec : Codec,
) -> Int32 = "mbt_avcodec_open_context"

///|
#borrow(ctx, codec, dict)
extern "C" fn mbt_avcodec_open_context_opts(
  ctx : CodecContext,
  codec : Codec,
  dict : @AvUtil.Dictionary,
) -> Int32 = "mbt_avcodec_open_context_opts"

///|
/// Open the context with `codec` (`avcodec_open2`). Raises
/// `FFmpegError` on failure — including opening an already-open or
/// closed context (`AVERROR(EINVAL)`). `options` is forwarded as the
/// `avcodec_open2` dictionary (recognized keys consumed); `None` passes
/// no options.
pub fn CodecContext::open_with_options(
  self : CodecContext,
  codec : Codec,
  options : @AvUtil.Dictionary?,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let rc = match options {
    Some(dict) => mbt_avcodec_open_context_opts(self, codec, dict)
    None => mbt_avcodec_open_context(self, codec)
  }
  @FfmpegRuntime.check(rc)
}

///|
/// Open the context with `codec` (`avcodec_open2`, no options).
pub fn open_decoder(
  ctx : CodecContext,
  codec : Codec,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  ctx.open_with_options(codec, None)
}

///|
/// Method alias for `open_decoder(self, codec)`.
pub fn CodecContext::open(
  self : CodecContext,
  codec : Codec,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.open_with_options(codec, None)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_close_context(ctx : CodecContext) -> Unit = "mbt_avcodec_close_context"

///|
/// Explicitly free the context (idempotent). The GC finalizer frees
/// it on drop if this is never called.
pub fn CodecContext::close(self : CodecContext) -> Unit {
  mbt_avcodec_close_context(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_is_open(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_is_open"

///|
/// Whether `open` has succeeded and `close` has not (yet) run.
pub fn CodecContext::is_open(self : CodecContext) -> Bool {
  mbt_avcodec_context_is_open(self) != 0
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_codec_id(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_codec_id"

///|
/// Numeric `AVCodecID` bound to this context (`AV_CODEC_ID_NONE`
/// when closed). Cheap codec-id helper set (see the `CodecParameters`
/// note at the top of this file).
pub fn CodecContext::codec_id(self : CodecContext) -> Int32 {
  mbt_avcodec_context_codec_id(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_sample_rate(
  ctx : CodecContext,
  sample_rate : Int32,
) -> Int32 = "mbt_avcodec_context_set_sample_rate"

///|
/// Set `sample_rate` before `open` (hand-built decoders without
/// stream parameters; some decoders such as PCM refuse to open with
/// a zero rate). Raises `FFmpegError(EINVAL)` when already open,
/// closed, or `sample_rate <= 0`.
pub fn CodecContext::set_sample_rate(
  self : CodecContext,
  sample_rate : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_sample_rate(self, sample_rate))
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_channels(
  ctx : CodecContext,
  channels : Int32,
) -> Int32 = "mbt_avcodec_context_set_channels"

///|
/// Set a default channel layout with `channels` channels before
/// `open` (`av_channel_layout_default`). Same failure contract as
/// `set_sample_rate`.
pub fn CodecContext::set_channels(
  self : CodecContext,
  channels : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_channels(self, channels))
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_is_closed(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_is_closed"

///|
/// Whether `close()` has already released the underlying `AVCodecContext`.
pub fn CodecContext::is_closed(self : CodecContext) -> Bool {
  mbt_avcodec_context_is_closed(self) != 0
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_channel_layout(
  ctx : CodecContext,
  mask : UInt64,
) -> Int32 = "mbt_avcodec_context_set_channel_layout"

///|
/// Set `ch_layout` from an `AV_CH_LAYOUT_*` mask before `open`.
pub fn CodecContext::set_channel_layout(
  self : CodecContext,
  mask : UInt64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_channel_layout(self, mask))
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_width(
  ctx : CodecContext,
  v : Int32,
) -> Int32 = "mbt_avcodec_context_set_width"

///|
/// Set encoder/decoder pixel width before `open`.
pub fn CodecContext::set_width(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_width(self, v))
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_height(
  ctx : CodecContext,
  v : Int32,
) -> Int32 = "mbt_avcodec_context_set_height"

///|
/// Set encoder/decoder pixel height before `open`.
pub fn CodecContext::set_height(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_height(self, v))
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_pix_fmt(
  ctx : CodecContext,
  v : Int32,
) -> Int32 = "mbt_avcodec_context_set_pix_fmt"

///|
/// Set encoder pixel format (`AVPixelFormat`) before `open`.
pub fn CodecContext::set_pix_fmt(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_pix_fmt(self, v))
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_sample_fmt(
  ctx : CodecContext,
  v : Int32,
) -> Int32 = "mbt_avcodec_context_set_sample_fmt"

///|
/// Set encoder sample format (`AVSampleFormat`) before `open`.
pub fn CodecContext::set_sample_fmt(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_sample_fmt(self, v))
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_bit_rate(
  ctx : CodecContext,
  v : Int64,
) -> Int32 = "mbt_avcodec_context_set_bit_rate"

///|
/// Set encoder bit rate (bits/s) before `open`.
pub fn CodecContext::set_bit_rate(
  self : CodecContext,
  v : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_bit_rate(self, v))
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_gop_size(
  ctx : CodecContext,
  v : Int32,
) -> Int32 = "mbt_avcodec_context_set_gop_size"

///|
/// Set encoder GOP size before `open`.
pub fn CodecContext::set_gop_size(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_gop_size(self, v))
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_max_b_frames(
  ctx : CodecContext,
  v : Int32,
) -> Int32 = "mbt_avcodec_context_set_max_b_frames"

///|
/// Set encoder `max_b_frames` before `open`.
pub fn CodecContext::set_max_b_frames(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_max_b_frames(self, v))
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_time_base(
  ctx : CodecContext,
  num : Int64,
  den : Int64,
) -> Int32 = "mbt_avcodec_context_set_time_base"

///|
/// Set encoder time base (`AVRational`) before `open`.
pub fn CodecContext::set_time_base(
  self : CodecContext,
  tb : @AvUtil.Rational,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_time_base(self, tb.num, tb.den))
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_codec_type(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_codec_type"

///|
/// `AVMediaType` bound to this context (`AVMEDIA_TYPE_UNKNOWN` when closed).
pub fn CodecContext::codec_type(self : CodecContext) -> Int32 {
  mbt_avcodec_context_codec_type(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_sample_rate(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_sample_rate"

///|
/// Sample rate in Hz (0 when closed/unset).
pub fn CodecContext::sample_rate(self : CodecContext) -> Int32 {
  mbt_avcodec_context_sample_rate(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_channels(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_channels"

///|
/// Channel count (`ch_layout.nb_channels`; 0 when closed/unset).
pub fn CodecContext::channels(self : CodecContext) -> Int32 {
  mbt_avcodec_context_channels(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_channel_layout(ctx : CodecContext) -> UInt64 = "mbt_avcodec_context_channel_layout"

///|
/// Native-order `AV_CH_LAYOUT_*` mask (0 when closed or non-native order).
pub fn CodecContext::channel_layout(self : CodecContext) -> UInt64 {
  mbt_avcodec_context_channel_layout(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_width(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_width"

///|
/// Pixel width (0 when closed/unset).
pub fn CodecContext::width(self : CodecContext) -> Int32 {
  mbt_avcodec_context_width(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_height(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_height"

///|
/// Pixel height (0 when closed/unset).
pub fn CodecContext::height(self : CodecContext) -> Int32 {
  mbt_avcodec_context_height(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_pix_fmt(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_pix_fmt"

///|
/// Pixel format (`AVPixelFormat`; `AV_PIX_FMT_NONE` when closed).
pub fn CodecContext::pix_fmt(self : CodecContext) -> Int32 {
  mbt_avcodec_context_pix_fmt(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_sample_fmt(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_sample_fmt"

///|
/// Sample format (`AVSampleFormat`; `AV_SAMPLE_FMT_NONE` when closed).
pub fn CodecContext::sample_fmt(self : CodecContext) -> Int32 {
  mbt_avcodec_context_sample_fmt(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_bit_rate(ctx : CodecContext) -> Int64 = "mbt_avcodec_context_bit_rate"

///|
/// Bit rate in bits/s (0 when closed/unset).
pub fn CodecContext::bit_rate(self : CodecContext) -> Int64 {
  mbt_avcodec_context_bit_rate(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_gop_size(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_gop_size"

///|
/// Encoder GOP size (0 when closed/unset).
pub fn CodecContext::gop_size(self : CodecContext) -> Int32 {
  mbt_avcodec_context_gop_size(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_max_b_frames(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_max_b_frames"

///|
/// Encoder `max_b_frames` (0 when closed/unset).
pub fn CodecContext::max_b_frames(self : CodecContext) -> Int32 {
  mbt_avcodec_context_max_b_frames(self)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_time_base_num(ctx : CodecContext) -> Int64 = "mbt_avcodec_context_time_base_num"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_time_base_den(ctx : CodecContext) -> Int64 = "mbt_avcodec_context_time_base_den"

///|
/// Encoder/decoder time base as a `Rational` (`0/0` when closed).
pub fn CodecContext::time_base(self : CodecContext) -> @AvUtil.Rational {
  @AvUtil.Rational::new(
    mbt_avcodec_context_time_base_num(self),
    mbt_avcodec_context_time_base_den(self),
  )
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_flush_buffers(ctx : CodecContext) -> Int32 = "mbt_avcodec_flush_buffers"

///|
/// Reset the codec internal state (`avcodec_flush_buffers`). Raises
/// `FFmpegError(EINVAL)` when the context is not open.
pub fn CodecContext::flush_buffers(
  self : CodecContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_flush_buffers(self))
}

// ------------------------------------------------------------------
// Packet: owning AVPacket*
// ------------------------------------------------------------------

///|
/// GC-tracked handle owning an `AVPacket*` (`av_packet_alloc` /
/// `av_packet_free` finalizer). `close()` is the explicit, idempotent
/// alternative to dropping the last reference; `unref()` releases
/// only the payload (`av_packet_unref`), keeping the allocation
/// reusable. After `close`, payload accessors read as an empty
/// packet (size 0, empty data, `AV_NOPTS_VALUE` timestamps).
pub type Packet

///|
/// A raw `AVPacket*` produced by AvCodec glue. `#external`: a bare
/// pointer with no finalizer — packets are owned through `Packet`,
/// never through this type. `NULL` is legitimate; test with
/// `PacketRawPtr::is_null`. Never dereferenced from MoonBit; pass
/// through to other packages' C glue (AvFormat demuxing fills packets
/// via `mbt_avcodec_wrap_packet`).
#external
priv type PacketRawPtr

///|
/// Cross-package contract (see glue.c): `av_packet_alloc()` unwrapped
/// (raw `AVPacket*`, possibly NULL). Ownership stays with the caller
/// until `mbt_avcodec_wrap_packet`.
extern "C" fn mbt_avcodec_packet_new_raw() -> PacketRawPtr = "mbt_avcodec_packet_new_raw"

///|
/// Cross-package contract (see glue.c): wrap an owned `AVPacket*` as
/// a `Packet`; the finalizer takes ownership (`av_packet_free` on
/// drop). NULL input yields NULL — check `PacketRawPtr::is_null`
/// first when NULL is possible.
#borrow(p)
extern "C" fn mbt_avcodec_wrap_packet(p : PacketRawPtr) -> Packet = "mbt_avcodec_wrap_packet"

///|
/// Cross-package contract (see glue.c): borrowed raw `AVPacket*` for
/// a `Packet` handle, or NULL when the handle is closed/null.
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_ptr(pkt : Packet) -> PacketRawPtr = "mbt_avcodec_packet_ptr"

///|
/// Cross-package contract (see glue.c): `1` iff the raw pointer is
/// NULL.
#borrow(p)
extern "C" fn mbt_avcodec_packet_is_null(p : PacketRawPtr) -> Int32 = "mbt_avcodec_packet_is_null"

///|
/// Allocate a fresh empty packet (`av_packet_alloc` +
/// `mbt_avcodec_wrap_packet`). Raises `FFmpegError` (`ENOMEM`) if
/// libavcodec cannot allocate.
pub fn Packet::new() -> Packet raise @FfmpegRuntime.FFmpegError {
  let raw = mbt_avcodec_packet_new_raw()
  if mbt_avcodec_packet_is_null(raw) != 0 {
    // AVERROR(ENOMEM) on POSIX.
    let code = -12
    raise @FfmpegRuntime.FFmpegError(code~, message=error_message(code))
  }
  mbt_avcodec_wrap_packet(raw)
}

///|
/// Alias for `Packet::new()`.
pub fn new_packet() -> Packet raise @FfmpegRuntime.FFmpegError {
  Packet::new()
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_close(pkt : Packet) -> Unit = "mbt_avcodec_packet_close"

///|
/// Explicitly free the packet (idempotent).
pub fn Packet::close(self : Packet) -> Unit {
  mbt_avcodec_packet_close(self)
}

///|
/// Whether `close()` has already released the underlying `AVPacket`.
pub fn Packet::is_closed(self : Packet) -> Bool {
  mbt_avcodec_packet_is_null(mbt_avcodec_packet_ptr(self)) != 0
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_unref(pkt : Packet) -> Unit = "mbt_avcodec_packet_unref"

///|
/// Release the packet payload (`av_packet_unref`), keeping the
/// allocation reusable. No-op on a closed packet.
pub fn Packet::unref(self : Packet) -> Unit {
  mbt_avcodec_packet_unref(self)
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_data(pkt : Packet) -> Bytes = "mbt_avcodec_packet_data"

///|
/// Packet payload (`data[0..size]`) copied into fresh `Bytes`;
/// empty for an empty/unref'd/closed packet.
pub fn Packet::data(self : Packet) -> Bytes {
  mbt_avcodec_packet_data(self)
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_size(pkt : Packet) -> Int32 = "mbt_avcodec_packet_size"

///|
/// Payload size in bytes (0 for a closed packet).
pub fn Packet::size(self : Packet) -> Int32 {
  mbt_avcodec_packet_size(self)
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_pts(pkt : Packet) -> Int64 = "mbt_avcodec_packet_pts"

///|
/// Presentation timestamp in stream time-base units, or
/// `AV_NOPTS_VALUE` (`INT64_MIN`) when unset/closed.
pub fn Packet::pts(self : Packet) -> Int64 {
  mbt_avcodec_packet_pts(self)
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_dts(pkt : Packet) -> Int64 = "mbt_avcodec_packet_dts"

///|
/// Decompression timestamp in stream time-base units, or
/// `AV_NOPTS_VALUE` (`INT64_MIN`) when unset/closed.
pub fn Packet::dts(self : Packet) -> Int64 {
  mbt_avcodec_packet_dts(self)
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_stream_index(pkt : Packet) -> Int32 = "mbt_avcodec_packet_stream_index"

///|
/// Stream index this packet belongs to (0 for a closed packet).
pub fn Packet::stream_index(self : Packet) -> Int32 {
  mbt_avcodec_packet_stream_index(self)
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_flags(pkt : Packet) -> Int32 = "mbt_avcodec_packet_flags"

///|
/// `AV_PKT_FLAG_*` bitfield (0 for a closed packet).
pub fn Packet::flags(self : Packet) -> Int32 {
  mbt_avcodec_packet_flags(self)
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_duration(pkt : Packet) -> Int64 = "mbt_avcodec_packet_duration"

///|
/// Packet duration in stream time-base units (0 when unset/closed).
pub fn Packet::duration(self : Packet) -> Int64 {
  mbt_avcodec_packet_duration(self)
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_set_pts(pkt : Packet, v : Int64) -> Int32 = "mbt_avcodec_packet_set_pts"

///|
/// Set presentation timestamp. Raises `FFmpegError(EINVAL)` if closed.
pub fn Packet::set_pts(
  self : Packet,
  v : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_packet_set_pts(self, v))
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_set_dts(pkt : Packet, v : Int64) -> Int32 = "mbt_avcodec_packet_set_dts"

///|
/// Set decompression timestamp. Raises `FFmpegError(EINVAL)` if closed.
pub fn Packet::set_dts(
  self : Packet,
  v : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_packet_set_dts(self, v))
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_set_duration(pkt : Packet, v : Int64) -> Int32 = "mbt_avcodec_packet_set_duration"

///|
/// Set packet duration. Raises `FFmpegError(EINVAL)` if closed.
pub fn Packet::set_duration(
  self : Packet,
  v : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_packet_set_duration(self, v))
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_set_stream_index(
  pkt : Packet,
  v : Int32,
) -> Int32 = "mbt_avcodec_packet_set_stream_index"

///|
/// Set stream index. Raises `FFmpegError(EINVAL)` if closed.
pub fn Packet::set_stream_index(
  self : Packet,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_packet_set_stream_index(self, v))
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_set_flags(pkt : Packet, v : Int32) -> Int32 = "mbt_avcodec_packet_set_flags"

///|
/// Set `AV_PKT_FLAG_*` bitfield. Raises `FFmpegError(EINVAL)` if closed.
pub fn Packet::set_flags(
  self : Packet,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_packet_set_flags(self, v))
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_rescale_ts(
  pkt : Packet,
  src_num : Int64,
  src_den : Int64,
  dst_num : Int64,
  dst_den : Int64,
) -> Int32 = "mbt_avcodec_packet_rescale_ts"

///|
/// Rescale `pts`/`dts`/`duration` from `src_tb` to `dst_tb`
/// (`av_packet_rescale_ts`). Raises `FFmpegError(EINVAL)` if closed
/// or either time base has a zero denominator.
pub fn Packet::rescale_ts(
  self : Packet,
  src_tb : @AvUtil.Rational,
  dst_tb : @AvUtil.Rational,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avcodec_packet_rescale_ts(
      self,
      src_tb.num,
      src_tb.den,
      dst_tb.num,
      dst_tb.den,
    ),
  )
}

///|
#borrow(pkt, data)
extern "C" fn mbt_avcodec_packet_set_data(pkt : Packet, data : Bytes) -> Int32 = "mbt_avcodec_packet_set_data"

///|
/// Replace the payload with a copy of `data` (`av_packet_unref` +
/// `av_new_packet` + memcpy). Raises `FFmpegError` on a closed
/// packet (`EINVAL`) or allocation failure. (Demuxed packets from
/// AvFormat arrive already filled via `mbt_avcodec_wrap_packet`;
/// this setter exists for hand-built packets, e.g. tests.)
pub fn Packet::set_data(
  self : Packet,
  data : Bytes,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_packet_set_data(self, data))
}

///|
/// Allocate a packet pre-filled with a copy of `data`.
pub fn Packet::with_data(
  data : Bytes,
) -> Packet raise @FfmpegRuntime.FFmpegError {
  let pkt = Packet::new()
  pkt.set_data(data)
  pkt
}

// ------------------------------------------------------------------
// Decode loop: send_packet / receive_frame
// ------------------------------------------------------------------

///|
/// AvUtil cross-package contract (implemented in AvUtil/glue.c,
/// declared here per docs/PORTING.md): `av_frame_alloc()` unwrapped.
#external
priv type RawFramePtr

///|
#borrow(p)
extern "C" fn mbt_avutil_frame_is_null(p : RawFramePtr) -> Int32 = "mbt_avutil_frame_is_null"

///|
/// AvUtil cross-package contract: wrap an owned `AVFrame*` as a
/// `@AvUtil.Frame` (finalizer frees). NULL in -> NULL out; callers
/// null-check via `FrameRawPtr::is_null` first.
#borrow(p)
extern "C" fn mbt_avutil_wrap_frame(p : RawFramePtr) -> @AvUtil.Frame = "mbt_avutil_wrap_frame"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_receive_frame_raw(ctx : CodecContext) -> RawFramePtr = "mbt_avcodec_receive_frame_raw"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_last_receive_rc(ctx : CodecContext) -> Int32 = "mbt_avcodec_last_receive_rc"

///|
/// `AVERROR(EAGAIN)` of the linked libavutil (from headers in C).
extern "C" fn mbt_avcodec_error_eagain() -> Int32 = "mbt_avcodec_error_eagain"

///|
/// `AVERROR_EOF` of the linked libavutil (from headers in C).
extern "C" fn mbt_avcodec_error_eof() -> Int32 = "mbt_avcodec_error_eof"

///|
#borrow(ctx, pkt)
extern "C" fn mbt_avcodec_send_packet(
  ctx : CodecContext,
  pkt : Packet,
) -> Int32 = "mbt_avcodec_send_packet"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_send_packet_flush(ctx : CodecContext) -> Int32 = "mbt_avcodec_send_packet_flush"

///|
/// Feed one packet to the decoder (`avcodec_send_packet`). `None`
/// sends the flush/EOF signal (`avcodec_send_packet(ctx, NULL)`):
/// after draining with `receive_frame*_outcome` until `Eof`, no more
/// frames will arrive. Raises `FFmpegError` on failure — including
/// `AVERROR(EAGAIN)` when the decoder must be drained first (receive
/// frames, then retry the SAME packet; the code distinguishes this
/// case) and `AVERROR(EINVAL)` when the context is not open or has
/// been closed. The packet is borrowed: ownership stays with the
/// caller (unref/reuse it after a successful send).
pub fn send_packet(
  ctx : CodecContext,
  pkt : Packet?,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let rc = match pkt {
    Some(p) => mbt_avcodec_send_packet(ctx, p)
    None => mbt_avcodec_send_packet_flush(ctx)
  }
  @FfmpegRuntime.check(rc)
}

///|
/// Method alias for `send_packet(self, pkt)`.
pub fn CodecContext::send_packet(
  self : CodecContext,
  pkt : Packet?,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  send_packet(self, pkt)
}

///|
/// One `avcodec_receive_frame` attempt, with EOF/EAGAIN as values
/// (see `ReceiveOutcome`). Raises `FFmpegError` on real failures —
/// including `AVERROR(EINVAL)` when called before `open` — and on
/// allocation failure of the fresh output frame.
pub fn receive_frame_outcome(
  ctx : CodecContext,
) -> ReceiveOutcome raise @FfmpegRuntime.FFmpegError {
  let raw = mbt_avcodec_receive_frame_raw(ctx)
  if mbt_avutil_frame_is_null(raw) == 0 {
    ReceiveOutcome::Frame(mbt_avutil_wrap_frame(raw))
  } else {
    let rc = mbt_avcodec_last_receive_rc(ctx)
    if rc == mbt_avcodec_error_eagain() {
      ReceiveOutcome::Eagain
    } else if rc == mbt_avcodec_error_eof() {
      ReceiveOutcome::Eof
    } else {
      raise @FfmpegRuntime.FFmpegError(code=rc, message=error_message(rc))
    }
  }
}

///|
/// Method alias for `receive_frame_outcome(self)`.
pub fn CodecContext::receive_frame_outcome(
  self : CodecContext,
) -> ReceiveOutcome raise @FfmpegRuntime.FFmpegError {
  receive_frame_outcome(self)
}

///|
/// Convenience form of `receive_frame_outcome`: `Some(frame)` when a
/// frame was decoded, `None` iff the decoder would block
/// (`AVERROR(EAGAIN)` — send another packet). End-of-stream after
/// flush is DISTINGUISHED by raising `FFmpegError` with code
/// `AVERROR_EOF` (EOF only arises on the receive side after the
/// send-side flush signal); other failures raise as in
/// `receive_frame_outcome`. Prefer `receive_frame_outcome` in decode
/// loops that want EOF as a plain value.
pub fn receive_frame(
  ctx : CodecContext,
) -> @AvUtil.Frame? raise @FfmpegRuntime.FFmpegError {
  match receive_frame_outcome(ctx) {
    ReceiveOutcome::Frame(frame) => Some(frame)
    ReceiveOutcome::Eagain => None
    ReceiveOutcome::Eof => {
      let code = mbt_avcodec_error_eof()
      raise @FfmpegRuntime.FFmpegError(code~, message=error_message(code))
    }
  }
}

///|
/// Method alias for `receive_frame(self)`.
pub fn CodecContext::receive_frame(
  self : CodecContext,
) -> @AvUtil.Frame? raise @FfmpegRuntime.FFmpegError {
  receive_frame(self)
}

// ------------------------------------------------------------------
// CodecParameters: owning AVCodecParameters*
// ------------------------------------------------------------------

///|
/// GC-tracked handle owning an `AVCodecParameters*`
/// (`avcodec_parameters_alloc` / `avcodec_parameters_free` finalizer).
/// `close()` is the explicit, idempotent alternative; after `close`,
/// accessors read as empty (0 / unknown / empty extradata).
pub type CodecParameters

///|
#external
priv type NullableCodecParameters

///|
#borrow(p)
extern "C" fn mbt_avcodec_parameters_is_null(
  p : NullableCodecParameters,
) -> Int32 = "mbt_avcodec_parameters_is_null"

///|
#borrow(p)
extern "C" fn mbt_avcodec_assume_parameters(
  p : NullableCodecParameters,
) -> CodecParameters = "mbt_avcodec_assume_parameters"

///|
fn adopt_parameters(p : NullableCodecParameters) -> CodecParameters? {
  if mbt_avcodec_parameters_is_null(p) != 0 {
    None
  } else {
    Some(mbt_avcodec_assume_parameters(p))
  }
}

///|
extern "C" fn mbt_avcodec_parameters_alloc() -> NullableCodecParameters = "mbt_avcodec_parameters_alloc"

///|
/// Allocate an empty `AVCodecParameters` (`avcodec_parameters_alloc`).
pub fn CodecParameters::new() -> CodecParameters raise @FfmpegRuntime.FFmpegError {
  match adopt_parameters(mbt_avcodec_parameters_alloc()) {
    Some(par) => par
    None => {
      let code = -12
      raise @FfmpegRuntime.FFmpegError(code~, message=error_message(code))
    }
  }
}

///|
#borrow(par)
extern "C" fn mbt_avcodec_parameters_close(par : CodecParameters) -> Unit = "mbt_avcodec_parameters_close"

///|
/// Explicitly free the parameters (idempotent).
pub fn CodecParameters::close(self : CodecParameters) -> Unit {
  mbt_avcodec_parameters_close(self)
}

///|
/// Whether `close()` has already released the underlying parameters.
pub fn CodecParameters::is_closed(self : CodecParameters) -> Bool {
  mbt_avcodec_parameters_is_null(mbt_avcodec_parameters_ptr_as_nullable(self)) !=
  0
}

///|
#borrow(par)
extern "C" fn mbt_avcodec_parameters_ptr_as_nullable(
  par : CodecParameters,
) -> NullableCodecParameters = "mbt_avcodec_parameters_ptr"

///|
#borrow(par)
extern "C" fn mbt_avcodec_parameters_codec_type(par : CodecParameters) -> Int32 = "mbt_avcodec_parameters_codec_type"

///|
/// `AVMediaType` (`AVMEDIA_TYPE_UNKNOWN` when closed).
pub fn CodecParameters::codec_type(self : CodecParameters) -> Int32 {
  mbt_avcodec_parameters_codec_type(self)
}

///|
#borrow(par)
extern "C" fn mbt_avcodec_parameters_codec_id(par : CodecParameters) -> Int32 = "mbt_avcodec_parameters_codec_id"

///|
/// Numeric `AVCodecID` (`AV_CODEC_ID_NONE` when closed).
pub fn CodecParameters::codec_id(self : CodecParameters) -> Int32 {
  mbt_avcodec_parameters_codec_id(self)
}

///|
#borrow(par)
extern "C" fn mbt_avcodec_parameters_width(par : CodecParameters) -> Int32 = "mbt_avcodec_parameters_width"

///|
/// Video width in pixels (0 when closed/unset).
pub fn CodecParameters::width(self : CodecParameters) -> Int32 {
  mbt_avcodec_parameters_width(self)
}

///|
#borrow(par)
extern "C" fn mbt_avcodec_parameters_height(par : CodecParameters) -> Int32 = "mbt_avcodec_parameters_height"

///|
/// Video height in pixels (0 when closed/unset).
pub fn CodecParameters::height(self : CodecParameters) -> Int32 {
  mbt_avcodec_parameters_height(self)
}

///|
#borrow(par)
extern "C" fn mbt_avcodec_parameters_format(par : CodecParameters) -> Int32 = "mbt_avcodec_parameters_format"

///|
/// Pixel or sample format (`AVPixelFormat` / `AVSampleFormat`; -1 when closed).
pub fn CodecParameters::format(self : CodecParameters) -> Int32 {
  mbt_avcodec_parameters_format(self)
}

///|
#borrow(par)
extern "C" fn mbt_avcodec_parameters_sample_rate(
  par : CodecParameters,
) -> Int32 = "mbt_avcodec_parameters_sample_rate"

///|
/// Audio sample rate in Hz (0 when closed/unset).
pub fn CodecParameters::sample_rate(self : CodecParameters) -> Int32 {
  mbt_avcodec_parameters_sample_rate(self)
}

///|
#borrow(par)
extern "C" fn mbt_avcodec_parameters_channels(par : CodecParameters) -> Int32 = "mbt_avcodec_parameters_channels"

///|
/// Audio channel count (0 when closed/unset).
pub fn CodecParameters::channels(self : CodecParameters) -> Int32 {
  mbt_avcodec_parameters_channels(self)
}

///|
#borrow(par)
extern "C" fn mbt_avcodec_parameters_bit_rate(par : CodecParameters) -> Int64 = "mbt_avcodec_parameters_bit_rate"

///|
/// Bit rate in bits/s (0 when closed/unset).
pub fn CodecParameters::bit_rate(self : CodecParameters) -> Int64 {
  mbt_avcodec_parameters_bit_rate(self)
}

///|
#borrow(par)
extern "C" fn mbt_avcodec_parameters_extradata(par : CodecParameters) -> Bytes = "mbt_avcodec_parameters_extradata"

///|
/// Codec extradata copied into fresh `Bytes` (empty when unset/closed).
pub fn CodecParameters::extradata(self : CodecParameters) -> Bytes {
  mbt_avcodec_parameters_extradata(self)
}

///|
#borrow(ctx, par)
extern "C" fn mbt_avcodec_parameters_to_context(
  ctx : CodecContext,
  par : CodecParameters,
) -> Int32 = "mbt_avcodec_parameters_to_context"

///|
/// Copy `params` into this context (`avcodec_parameters_to_context`).
/// Must be called before `open`. Raises `FFmpegError(EINVAL)` when
/// already open, closed, or `params` is closed.
pub fn CodecContext::from_parameters(
  self : CodecContext,
  params : CodecParameters,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_parameters_to_context(self, params))
}

///|
#borrow(par, ctx)
extern "C" fn mbt_avcodec_parameters_from_context(
  par : CodecParameters,
  ctx : CodecContext,
) -> Int32 = "mbt_avcodec_parameters_from_context"

///|
/// Allocate parameters and fill them from `ctx`
/// (`avcodec_parameters_from_context`). Typically called after `open`
/// so extradata is populated.
pub fn parameters_from_context(
  ctx : CodecContext,
) -> CodecParameters raise @FfmpegRuntime.FFmpegError {
  let par = CodecParameters::new()
  @FfmpegRuntime.check(mbt_avcodec_parameters_from_context(par, ctx))
  par
}

// ------------------------------------------------------------------
// Encode loop: send_frame / receive_packet
// ------------------------------------------------------------------

///|
#borrow(ctx, frame)
extern "C" fn mbt_avcodec_send_frame(
  ctx : CodecContext,
  frame : @AvUtil.Frame,
) -> Int32 = "mbt_avcodec_send_frame"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_send_frame_flush(ctx : CodecContext) -> Int32 = "mbt_avcodec_send_frame_flush"

///|
/// Feed one frame to the encoder (`avcodec_send_frame`). `None` sends
/// the flush/EOF signal. Raises `FFmpegError` on failure — including
/// `AVERROR(EAGAIN)` when the encoder must be drained first and
/// `AVERROR(EINVAL)` when the context is not open. The frame is
/// borrowed: ownership stays with the caller.
pub fn send_frame(
  ctx : CodecContext,
  frame : @AvUtil.Frame?,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let rc = match frame {
    Some(f) => mbt_avcodec_send_frame(ctx, f)
    None => mbt_avcodec_send_frame_flush(ctx)
  }
  @FfmpegRuntime.check(rc)
}

///|
/// Method alias for `send_frame(self, frame)`.
pub fn CodecContext::send_frame(
  self : CodecContext,
  frame : @AvUtil.Frame?,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  send_frame(self, frame)
}

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_receive_packet_raw(
  ctx : CodecContext,
) -> PacketRawPtr = "mbt_avcodec_receive_packet_raw"

///|
#borrow(p)
extern "C" fn mbt_avcodec_raw_packet_is_null(p : PacketRawPtr) -> Int32 = "mbt_avcodec_raw_packet_is_null"

///|
/// One `avcodec_receive_packet` attempt, with EOF/EAGAIN as values
/// (see `ReceivePacketOutcome`). Raises `FFmpegError` on real failures
/// and on allocation failure of the fresh output packet.
pub fn receive_packet_outcome(
  ctx : CodecContext,
) -> ReceivePacketOutcome raise @FfmpegRuntime.FFmpegError {
  let raw = mbt_avcodec_receive_packet_raw(ctx)
  if mbt_avcodec_raw_packet_is_null(raw) == 0 {
    ReceivePacketOutcome::Packet(mbt_avcodec_wrap_packet(raw))
  } else {
    let rc = mbt_avcodec_last_receive_rc(ctx)
    if rc == mbt_avcodec_error_eagain() {
      ReceivePacketOutcome::Eagain
    } else if rc == mbt_avcodec_error_eof() {
      ReceivePacketOutcome::Eof
    } else {
      raise @FfmpegRuntime.FFmpegError(code=rc, message=error_message(rc))
    }
  }
}

///|
/// Method alias for `receive_packet_outcome(self)`.
pub fn CodecContext::receive_packet_outcome(
  self : CodecContext,
) -> ReceivePacketOutcome raise @FfmpegRuntime.FFmpegError {
  receive_packet_outcome(self)
}

///|
/// Encode-side receive: `ReceivePacketOutcome` values, matching
/// `receive_packet_outcome`.
pub fn receive_packet(
  ctx : CodecContext,
) -> ReceivePacketOutcome raise @FfmpegRuntime.FFmpegError {
  receive_packet_outcome(ctx)
}

///|
/// Method alias for `receive_packet(self)`.
pub fn CodecContext::receive_packet(
  self : CodecContext,
) -> ReceivePacketOutcome raise @FfmpegRuntime.FFmpegError {
  receive_packet(self)
}

///|
#borrow(ctx, frame)
extern "C" fn mbt_avcodec_prepare_frame(
  ctx : CodecContext,
  frame : @AvUtil.Frame,
  nb_samples : Int32,
) -> Int32 = "mbt_avcodec_prepare_frame"

///|
/// Copy this context's video/audio parameters onto `frame` and
/// allocate plane buffers (`av_frame_get_buffer`). For audio,
/// `nb_samples` must be positive (or already set on the frame). AvUtil
/// `Frame` has no channel-layout setter; this is the supported way to
/// build encoder input frames.
pub fn CodecContext::prepare_frame(
  self : CodecContext,
  frame : @AvUtil.Frame,
  nb_samples : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_prepare_frame(self, frame, nb_samples))
}

///|
/// Allocate a fresh frame, copy this context's parameters onto it, and
/// allocate buffers. `nb_samples` is required for audio (ignored for
/// video when 0).
pub fn CodecContext::new_frame(
  self : CodecContext,
  nb_samples : Int32,
) -> @AvUtil.Frame raise @FfmpegRuntime.FFmpegError {
  let frame = @AvUtil.Frame::new()
  self.prepare_frame(frame, nb_samples)
  frame
}

///|
#borrow(frame)
extern "C" fn mbt_avcodec_frame_set_pts(
  frame : @AvUtil.Frame,
  pts : Int64,
) -> Int32 = "mbt_avcodec_frame_set_pts"

///|
#borrow(frame)
extern "C" fn mbt_avcodec_frame_pts(frame : @AvUtil.Frame) -> Int64 = "mbt_avcodec_frame_pts"

///|
/// Set `AVFrame.pts` on an AvUtil frame (AvUtil has no pts accessor).
pub fn set_frame_pts(
  frame : @AvUtil.Frame,
  pts : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_frame_set_pts(frame, pts))
}

///|
/// Read `AVFrame.pts` (`AV_NOPTS_VALUE` when unset/closed).
pub fn frame_pts(frame : @AvUtil.Frame) -> Int64 {
  mbt_avcodec_frame_pts(frame)
}

// ------------------------------------------------------------------
// BitstreamFilter: owning AVBSFContext*
// ------------------------------------------------------------------

///|
/// GC-tracked handle owning an `AVBSFContext*`.
pub type BitstreamFilter

///|
#external
priv type NullableBitstreamFilter

///|
#borrow(name, errbuf)
extern "C" fn mbt_avcodec_bsf_alloc(
  name : Bytes,
  errbuf : FixedArray[Int32],
) -> NullableBitstreamFilter = "mbt_avcodec_bsf_alloc"

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_bsf_is_null(p : NullableBitstreamFilter) -> Int32 = "mbt_ffmpeg_bsf_is_null"

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_assume_bsf(
  p : NullableBitstreamFilter,
) -> BitstreamFilter = "mbt_ffmpeg_assume_bsf"

///|
#borrow(name)
extern "C" fn mbt_avcodec_bsf_exists(name : Bytes) -> Int32 = "mbt_avcodec_bsf_exists"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_bsf_close(ctx : BitstreamFilter) -> Unit = "mbt_avcodec_bsf_close"

///|
#borrow(ctx, par)
extern "C" fn mbt_avcodec_bsf_set_input_parameters(
  ctx : BitstreamFilter,
  par : CodecParameters,
) -> Int32 = "mbt_avcodec_bsf_set_input_parameters"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_bsf_init(ctx : BitstreamFilter) -> Int32 = "mbt_avcodec_bsf_init"

///|
#borrow(ctx, pkt)
extern "C" fn mbt_avcodec_bsf_send_packet(
  ctx : BitstreamFilter,
  pkt : Packet,
) -> Int32 = "mbt_avcodec_bsf_send_packet"

///|
#borrow(ctx, pkt)
extern "C" fn mbt_avcodec_bsf_receive_packet(
  ctx : BitstreamFilter,
  pkt : Packet,
) -> Int32 = "mbt_avcodec_bsf_receive_packet"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_bsf_flush(ctx : BitstreamFilter) -> Int32 = "mbt_avcodec_bsf_flush"

///|
/// Whether a bitstream filter named `name` is registered
/// (`av_bsf_get_by_name`).
pub fn BitstreamFilter::exists(name : String) -> Bool {
  mbt_avcodec_bsf_exists(@utf8.encode(name)) == 1
}

///|
/// Allocate `AVBSFContext` for `name` (`av_bsf_alloc`). Call
/// `set_input_parameters` then `init` before send/receive.
pub fn BitstreamFilter::new(
  name : String,
) -> BitstreamFilter raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  let p = mbt_avcodec_bsf_alloc(@utf8.encode(name), errbuf)
  if mbt_ffmpeg_bsf_is_null(p) != 0 {
    let code = errbuf[0]
    let code = if code == 0 { -2 } else { code }
    raise @FfmpegRuntime.FFmpegError(code~, message=error_message(code))
  }
  mbt_ffmpeg_assume_bsf(p)
}

///|
/// Copy `params` onto `AVBSFContext.par_in`.
pub fn BitstreamFilter::set_input_parameters(
  self : BitstreamFilter,
  params : CodecParameters,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_bsf_set_input_parameters(self, params))
}

///|
/// `av_bsf_init`.
pub fn BitstreamFilter::init(
  self : BitstreamFilter,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_bsf_init(self))
}

///|
/// `av_bsf_send_packet`. The packet is borrowed (cloned on the C side).
pub fn BitstreamFilter::send_packet(
  self : BitstreamFilter,
  pkt : Packet,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_bsf_send_packet(self, pkt))
}

///|
/// One `av_bsf_receive_packet` attempt. EAGAIN and EOF are values.
pub fn BitstreamFilter::receive_packet(
  self : BitstreamFilter,
) -> ReceivePacketOutcome raise @FfmpegRuntime.FFmpegError {
  let pkt = Packet::new()
  let rc = mbt_avcodec_bsf_receive_packet(self, pkt)
  if rc >= 0 {
    ReceivePacketOutcome::Packet(pkt)
  } else {
    pkt.close()
    if rc == mbt_avcodec_error_eagain() {
      ReceivePacketOutcome::Eagain
    } else if rc == mbt_avcodec_error_eof() {
      ReceivePacketOutcome::Eof
    } else {
      raise @FfmpegRuntime.FFmpegError(code=rc, message=error_message(rc))
    }
  }
}

///|
/// `av_bsf_flush`.
pub fn BitstreamFilter::flush(
  self : BitstreamFilter,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_bsf_flush(self))
}

///|
/// Explicit, idempotent close (`av_bsf_free`).
pub fn BitstreamFilter::close(self : BitstreamFilter) -> Unit {
  mbt_avcodec_bsf_close(self)
}

// ------------------------------------------------------------------
// CodecContext threading & hardware acceleration contexts
// ------------------------------------------------------------------

///|
#external
priv type NullableHwFramesContext

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_hwframes_is_null(p : NullableHwFramesContext) -> Int32 = "mbt_ffmpeg_hwframes_is_null"

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_assume_hwframes(
  p : NullableHwFramesContext,
) -> @AvUtil.HwFramesContext = "mbt_ffmpeg_assume_hwframes"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_thread_count(
  ctx : CodecContext,
  count : Int32,
) -> Int32 = "mbt_avcodec_context_set_thread_count"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_thread_count(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_thread_count"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_set_thread_type(
  ctx : CodecContext,
  thread_type : Int32,
) -> Int32 = "mbt_avcodec_context_set_thread_type"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_thread_type(ctx : CodecContext) -> Int32 = "mbt_avcodec_context_thread_type"

///|
#borrow(ctx, dev)
extern "C" fn mbt_avcodec_context_set_hw_device_ctx(
  ctx : CodecContext,
  dev : @AvUtil.HwDeviceContext,
) -> Int32 = "mbt_avcodec_context_set_hw_device_ctx"

///|
#borrow(ctx, frames)
extern "C" fn mbt_avcodec_context_set_hw_frames_ctx(
  ctx : CodecContext,
  frames : @AvUtil.HwFramesContext,
) -> Int32 = "mbt_avcodec_context_set_hw_frames_ctx"

///|
#borrow(ctx)
extern "C" fn mbt_avcodec_context_hw_frames_ctx(
  ctx : CodecContext,
) -> NullableHwFramesContext = "mbt_avcodec_context_hw_frames_ctx"

///|
/// Set codec thread_count before open (0 = auto).
pub fn CodecContext::set_thread_count(
  self : CodecContext,
  count : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_thread_count(self, count))
}

///|
/// Configured thread_count (0 when closed or auto).
pub fn CodecContext::thread_count(self : CodecContext) -> Int32 {
  mbt_avcodec_context_thread_count(self)
}

///|
/// Set codec thread_type bitmask (FF_THREAD_FRAME / FF_THREAD_SLICE) before open.
pub fn CodecContext::set_thread_type(
  self : CodecContext,
  thread_type : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_thread_type(self, thread_type))
}

///|
/// Configured thread_type bitmask (0 when closed/unset).
pub fn CodecContext::thread_type(self : CodecContext) -> Int32 {
  mbt_avcodec_context_thread_type(self)
}

///|
/// Attach an AVHWDeviceContext to this codec context before open (av_buffer_ref).
pub fn CodecContext::set_hw_device_ctx(
  self : CodecContext,
  dev : @AvUtil.HwDeviceContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_hw_device_ctx(self, dev))
}

///|
/// Attach an AVHWFramesContext to this codec context before open (av_buffer_ref).
pub fn CodecContext::set_hw_frames_ctx(
  self : CodecContext,
  frames : @AvUtil.HwFramesContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_context_set_hw_frames_ctx(self, frames))
}

///|
/// Return a new reference (av_buffer_ref) to the attached HwFramesContext, or None.
pub fn CodecContext::hw_frames_ctx(
  self : CodecContext,
) -> @AvUtil.HwFramesContext? {
  let p = mbt_avcodec_context_hw_frames_ctx(self)
  if mbt_ffmpeg_hwframes_is_null(p) != 0 {
    None
  } else {
    Some(mbt_ffmpeg_assume_hwframes(p))
  }
}

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_side_data_count(pkt : Packet) -> Int32 = "mbt_avcodec_packet_side_data_count"

///|
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_side_data_type_at(
  pkt : Packet,
  index : Int32,
) -> Int32 = "mbt_avcodec_packet_side_data_type_at"

///|
#borrow(pkt, foundbuf)
extern "C" fn mbt_avcodec_packet_side_data_get(
  pkt : Packet,
  data_type : Int32,
  foundbuf : FixedArray[Int32],
) -> Bytes = "mbt_avcodec_packet_side_data_get"

///|
#borrow(pkt, data)
extern "C" fn mbt_avcodec_packet_add_side_data(
  pkt : Packet,
  data_type : Int32,
  data : Bytes,
) -> Int32 = "mbt_avcodec_packet_add_side_data"

///|
/// Return all side_data type IDs currently attached to this Packet.
pub fn Packet::side_data_types(self : Packet) -> Array[Int32] {
  let n = mbt_avcodec_packet_side_data_count(self)
  let out : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    let t = mbt_avcodec_packet_side_data_type_at(self, i)
    if t >= 0 {
      out.push(t)
    }
  }
  out
}

///|
/// Read a copy of the side_data payload for data_type, or None if absent.
pub fn Packet::side_data(self : Packet, data_type : Int32) -> Bytes? {
  let foundbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  let b = mbt_avcodec_packet_side_data_get(self, data_type, foundbuf)
  if foundbuf[0] != 0 {
    Some(b)
  } else {
    None
  }
}

///|
/// Attach or replace a side_data entry of data_type on this Packet.
pub fn Packet::add_side_data(
  self : Packet,
  data_type : Int32,
  data : Bytes,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_packet_add_side_data(self, data_type, data))
}

///|
#borrow(ctx, pkt, statusbuf)
extern "C" fn mbt_avcodec_decode_subtitle(
  ctx : CodecContext,
  pkt : Packet,
  statusbuf : FixedArray[Int32],
) -> Bytes = "mbt_avcodec_decode_subtitle"

///|
#borrow(ctx, payload, statusbuf)
extern "C" fn mbt_avcodec_encode_subtitle(
  ctx : CodecContext,
  payload : Bytes,
  max_size : Int32,
  statusbuf : FixedArray[Int32],
) -> Bytes = "mbt_avcodec_encode_subtitle"

///|
/// Decode a subtitle packet (avcodec_decode_subtitle2).
pub fn CodecContext::decode_subtitle(
  self : CodecContext,
  pkt : Packet,
) -> Subtitle? raise @FfmpegRuntime.FFmpegError {
  let status : FixedArray[Int32] = FixedArray::make(1, 0)
  let raw = mbt_avcodec_decode_subtitle(self, pkt, status)
  let rc = status[0]
  if rc < 0 {
    @FfmpegRuntime.check(rc)
  }
  if rc == 0 {
    None
  } else {
    deserialize_subtitle(raw)
  }
}

///|
/// Encode a Subtitle into packet bytes (avcodec_encode_subtitle).
pub fn CodecContext::encode_subtitle(
  self : CodecContext,
  sub : Subtitle,
  max_size~ : Int32 = 65536,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  let status : FixedArray[Int32] = FixedArray::make(1, 0)
  let payload = serialize_subtitle(sub)
  let out = mbt_avcodec_encode_subtitle(self, payload, max_size, status)
  let rc = status[0]
  if rc < 0 {
    @FfmpegRuntime.check(rc)
  }
  out
}
