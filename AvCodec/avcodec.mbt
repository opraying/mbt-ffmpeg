///|
// port-status: smoke
//
// libavcodec (`opraying/ffmpeg/AvCodec`) — decode milestone.
//
// Day-one slice (versions, codec-id names, decoder existence) plus the
// rust-ffmpeg-shaped decoder side: borrowed `Codec` handles (never
// freed), owning `CodecContext` (typestate-lite: allocated with a codec,
// then explicitly `open`ed; send/receive before open raise EINVAL),
// owning `Packet`, and the `avcodec_send_packet` /
// `avcodec_receive_frame` loop returning `@AvUtil.Frame`. No encoder
// APIs this milestone (see docs/PORTING.md).
//
// `CodecParameters` from an `AVStream` is intentionally NOT here yet:
// streams/codecpar are owned by AvFormat, and no opaque codecpar
// handle contract exists on that side. Cheap codec-id helpers are
// provided instead (`Codec::id`, `CodecContext::codec_id`,
// `codec_name(Int32)`), plus before-open `set_sample_rate` /
// `set_channels` setters — the minimal substitute that lets a
// hand-built decoder (no stream to copy parameters from, e.g. raw
// PCM) open at all. Applying full stream parameters
// (`avcodec_parameters_to_context`) is a coordinator integration item
// once AvFormat exports its stream codecpar accessor contract.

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
/// Major version component of `LIBAVCODEC_VERSION_INT`.
pub fn version_major() -> UInt32 {
  (avcodec_version() >> 16) & 0xFFU
}

///|
/// Minor version component of `LIBAVCODEC_VERSION_INT`.
pub fn version_minor() -> UInt32 {
  (avcodec_version() >> 8) & 0xFFU
}

///|
/// Micro version component of `LIBAVCODEC_VERSION_INT`.
pub fn version_micro() -> UInt32 {
  avcodec_version() & 0xFFU
}

///|
/// Canonical FFmpeg name for a codec id (e.g. `"aac"`, `"h264"`), or
/// `"unknown"`-style text for unregistered ids per libavcodec.
pub fn codec_name(codec_id : Int32) -> String {
  @utf8.decode_lossy(mbt_avcodec_name_bytes(codec_id))
}

///|
/// `error_message` passthrough via FfmpegRuntime (shared av_strerror impl).
pub fn error_message(code : Int32) -> String {
  @FfmpegRuntime.error_message(code)
}

///|
/// Whether a decoder is registered under `name` (UTF-8 bytes).
pub fn decoder_exists(name : Bytes) -> Bool {
  mbt_avcodec_find_decoder_by_name(name) == 1
}

///|
/// `AV_CODEC_ID_NONE`: no codec (stable libavcodec ABI value).
pub const AV_CODEC_ID_NONE : Int32 = 0

///|
/// `AV_CODEC_ID_AAC` (stable libavcodec ABI value).
pub const AV_CODEC_ID_AAC : Int32 = 86018

///|
/// `AV_CODEC_ID_PCM_S16LE` (stable libavcodec ABI value).
pub const AV_CODEC_ID_PCM_S16LE : Int32 = 65536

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
/// Open the context with `codec` (`avcodec_open2`). Raises
/// `FFmpegError` on failure — including opening an already-open or
/// closed context (`AVERROR(EINVAL)`).
pub fn open_decoder(
  ctx : CodecContext,
  codec : Codec,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avcodec_open_context(ctx, codec))
}

///|
/// Method alias for `open_decoder(self, codec)`.
pub fn CodecContext::open(
  self : CodecContext,
  codec : Codec,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  open_decoder(self, codec)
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
pub type PacketRawPtr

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
/// Whether a raw packet pointer is NULL.
pub fn PacketRawPtr::is_null(self : PacketRawPtr) -> Bool {
  mbt_avcodec_packet_is_null(self) != 0
}

///|
/// Allocate a fresh empty packet (`av_packet_alloc` +
/// `mbt_avcodec_wrap_packet`). Raises `FFmpegError` (`ENOMEM`) if
/// libavcodec cannot allocate.
pub fn Packet::new() -> Packet raise @FfmpegRuntime.FFmpegError {
  let raw = mbt_avcodec_packet_new_raw()
  if raw.is_null() {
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
  mbt_avcodec_packet_ptr(self).is_null()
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
/// Outcome of one `avcodec_receive_frame` attempt. `Eagain` and `Eof`
/// are VALUES, not errors: `Eagain` means "send more input first",
/// `Eof` means "the flush signal (`send_packet(ctx, None)`) has been
/// fully drained — no more frames will ever arrive". Real decode
/// failures raise `FFmpegError` instead of appearing here.
pub enum ReceiveOutcome {
  /// A decoded frame (owning `@AvUtil.Frame`).
  Frame(@AvUtil.Frame)
  /// `AVERROR(EAGAIN)`: no frame available yet; send another packet.
  Eagain
  /// `AVERROR_EOF`: end-of-stream (only reachable after flush).
  Eof
}

///|
/// AvUtil cross-package contract (implemented in AvUtil/glue.c,
/// declared here per docs/PORTING.md): `av_frame_alloc()` unwrapped.
extern "C" fn mbt_avutil_frame_new_raw() -> @AvUtil.FrameRawPtr = "mbt_avutil_frame_new_raw"

///|
/// AvUtil cross-package contract: wrap an owned `AVFrame*` as a
/// `@AvUtil.Frame` (finalizer frees). NULL in -> NULL out; callers
/// null-check via `FrameRawPtr::is_null` first.
#borrow(p)
extern "C" fn mbt_avutil_wrap_frame(p : @AvUtil.FrameRawPtr) -> @AvUtil.Frame = "mbt_avutil_wrap_frame"

///|
#borrow(ctx, raw_frame)
extern "C" fn mbt_avcodec_receive_frame(
  ctx : CodecContext,
  raw_frame : @AvUtil.FrameRawPtr,
) -> Int32 = "mbt_avcodec_receive_frame"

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
  let raw = mbt_avutil_frame_new_raw()
  if raw.is_null() {
    // AVERROR(ENOMEM) on POSIX.
    let code = -12
    raise @FfmpegRuntime.FFmpegError(code~, message=error_message(code))
  }
  let rc = mbt_avcodec_receive_frame(ctx, raw)
  if rc >= 0 {
    ReceiveOutcome::Frame(mbt_avutil_wrap_frame(raw))
  } else {
    // Failure: release the untouched raw frame (wrap + close runs
    // the AvUtil finalizer path, `av_frame_free`).
    mbt_avutil_wrap_frame(raw).close()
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
