///|
// port-status: smoke
//
// libavformat (`opraying/ffmpeg/AvFormat`) — probe + READ milestone.
//
// `FormatContext` is a GC-tracked external-object handle: dropping the
// last MoonBit reference runs the C finalizer, which calls
// `avformat_close_input` (Class-A finalizer — direct, non-blocking).
// `close()` is the explicit, idempotent alternative. `read_packet`
// demuxes one `AVPacket` per call via `av_read_frame`: EOF is a value
// (`None`), not a raised error, mirroring rust-ffmpeg's `Eof` variant.
//
// Not-yet (recorded with reasons; see glue.c too):
//  - Custom AVIO / `open_input_from_bytes`: **Not-yet** — needs an
//    AVIOContext read/seek callback bridge (MoonBit upcalls) and
//    owner-outlives-pointer handling for the borrowed buffer object;
//    a later milestone, not a plain accessor.
//  - Muxing / output contexts (`avformat_alloc_output_context2`,
//    `avio_open`, `av_write_header`, `av_interleaved_write_frame`,
//    `av_write_trailer`): **Not-yet** — this is the READ milestone,
//    and muxing also needs stream/encoder creation owned by AvCodec.
//
// Paths are UTF-8 `Bytes` on day one (libav takes C strings; MoonBit
// `String` is UTF-16 on native and overlays convert via
// `String.to_bytes()`), never interior-NUL bytes.

///|
/// GC-tracked handle owning an `AVFormatContext*`. Not `#external`: the
/// value is a MoonBit external-object payload and `#external` would
/// suppress the decref that runs the close finalizer.
pub type FormatContext

///|
/// FFI stand-in for a nullable handle. `Option` of a GC type has no C ABI,
/// so C returns NULL or the wrapped handle as this `#external` type and
/// `adopt_format_context` turns it into `FormatContext?`.
#external
priv type NullableFormatContext

///|
/// `avformat_open_input` shim (see glue.c). `errbuf` is a 1-element
/// FixedArray used as the AVERROR out-channel.
#borrow(path, errbuf)
extern "C" fn mbt_avformat_open(
  path : Bytes,
  errbuf : FixedArray[Int32],
) -> NullableFormatContext = "mbt_avformat_open"

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_is_null(p : NullableFormatContext) -> Int32 = "mbt_ffmpeg_is_null"

///|
/// Reinterpret a non-NULL nullable handle as the owned GC handle type
/// (same pointer; the C side already wrapped it as an external object).
#borrow(p)
extern "C" fn mbt_ffmpeg_assume_format_context(
  p : NullableFormatContext,
) -> FormatContext = "mbt_ffmpeg_assume_format_context"

///|
/// Adopt a nullable C result; `None` iff the C pointer was NULL.
fn adopt_format_context(p : NullableFormatContext) -> FormatContext? {
  if mbt_ffmpeg_is_null(p) != 0 {
    None
  } else {
    Some(mbt_ffmpeg_assume_format_context(p))
  }
}

///|
/// Explicitly close the context (idempotent). The GC finalizer closes it
/// on drop if this is never called; `close` additionally releases the
/// underlying file/network resources deterministically.
#borrow(ctx)
extern "C" fn mbt_avformat_close(ctx : FormatContext) -> Unit = "mbt_avformat_close"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_find_stream_info(ctx : FormatContext) -> Int32 = "mbt_avformat_find_stream_info"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_count(ctx : FormatContext) -> Int32 = "mbt_avformat_stream_count"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_codec_name(
  ctx : FormatContext,
  index : Int32,
) -> Bytes = "mbt_avformat_stream_codec_name"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_duration(
  ctx : FormatContext,
  index : Int32,
) -> Int64 = "mbt_avformat_stream_duration"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_duration(ctx : FormatContext) -> Int64 = "mbt_avformat_duration"

///|
/// Raw `AVMEDIA_TYPE_UNKNOWN` (`-1`): usually treated as data.
pub const AVMEDIA_TYPE_UNKNOWN : Int32 = -1

///|
/// Raw `AVMEDIA_TYPE_VIDEO` (`0`).
pub const AVMEDIA_TYPE_VIDEO : Int32 = 0

///|
/// Raw `AVMEDIA_TYPE_AUDIO` (`1`).
pub const AVMEDIA_TYPE_AUDIO : Int32 = 1

///|
/// Raw `AVMEDIA_TYPE_DATA` (`2`): opaque, usually continuous.
pub const AVMEDIA_TYPE_DATA : Int32 = 2

///|
/// Raw `AVMEDIA_TYPE_SUBTITLE` (`3`).
pub const AVMEDIA_TYPE_SUBTITLE : Int32 = 3

///|
/// Raw `AVMEDIA_TYPE_ATTACHMENT` (`4`): opaque, usually sparse.
pub const AVMEDIA_TYPE_ATTACHMENT : Int32 = 4

///|
/// Raw `AVMEDIA_TYPE_NB` (`5`): count sentinel, not a real media type;
/// passed to `find_best_stream` it simply finds nothing.
pub const AVMEDIA_TYPE_NB : Int32 = 5

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_codec_id(
  ctx : FormatContext,
  index : Int32,
) -> Int32 = "mbt_avformat_stream_codec_id"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_media_type(
  ctx : FormatContext,
  index : Int32,
) -> Int32 = "mbt_avformat_stream_media_type"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_find_best_stream(
  ctx : FormatContext,
  media_type : Int32,
) -> Int32 = "mbt_avformat_find_best_stream"

///|
/// AvCodec contract (implemented in AvCodec/glue.c, declared here
/// against `@AvCodec.PacketRawPtr`): allocate a raw packet
/// (`av_packet_alloc`, possibly NULL). Ownership stays with the
/// caller until `mbt_avcodec_wrap_packet`.
extern "C" fn mbt_avcodec_packet_new_raw() -> @AvCodec.PacketRawPtr = "mbt_avcodec_packet_new_raw"

///|
/// AvCodec contract: adopt a raw packet into the owned GC handle
/// `@AvCodec.Packet` (its finalizer frees with `av_packet_free`).
/// Consumes the raw allocation; must not be called twice on one raw,
/// and never on a NULL raw (check `PacketRawPtr::is_null` first).
#borrow(raw)
extern "C" fn mbt_avcodec_wrap_packet(
  raw : @AvCodec.PacketRawPtr,
) -> @AvCodec.Packet = "mbt_avcodec_wrap_packet"

///|
#borrow(ctx, raw)
extern "C" fn mbt_avformat_read_frame(
  ctx : FormatContext,
  raw : @AvCodec.PacketRawPtr,
) -> Int32 = "mbt_avformat_read_frame"

///|
extern "C" fn mbt_avformat_eof_code() -> Int32 = "mbt_avformat_eof_code"

///|
/// Free a raw packet that was never wrapped (EOF/error paths only):
/// consumes the raw allocation.
#borrow(raw)
extern "C" fn mbt_avformat_free_raw_packet(raw : @AvCodec.PacketRawPtr) -> Unit = "mbt_avformat_free_raw_packet"

///|
/// Open a media file/URL for probing: `avformat_open_input` +
/// `avformat_find_stream_info`.
///
/// `path` is UTF-8 bytes without an interior NUL. Raises `FFmpegError`
/// with the libav error code on failure. The returned handle owns the
/// context (finalizer closes on drop).
pub fn open_input(
  path : Bytes,
) -> FormatContext raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  match adopt_format_context(mbt_avformat_open(path, errbuf)) {
    Some(ctx) => {
      let rc = mbt_avformat_find_stream_info(ctx)
      if rc < 0 {
        mbt_avformat_close(ctx)
        raise @FfmpegRuntime.FFmpegError(
          code=rc,
          message=@FfmpegRuntime.error_message(rc),
        )
      }
      ctx
    }
    None => {
      let code = errbuf[0]
      let code = if code == 0 { -2 } else { code }
      raise @FfmpegRuntime.FFmpegError(
        code~,
        message=@FfmpegRuntime.error_message(code),
      )
    }
  }
}

///|
/// Explicit, idempotent close; see the type doc. After `close`, probing
/// accessors behave as on an empty context (0 streams, no durations).
pub fn FormatContext::close(self : FormatContext) -> Unit {
  mbt_avformat_close(self)
}

///|
/// Number of streams discovered by `find_stream_info`.
pub fn FormatContext::stream_count(self : FormatContext) -> Int32 {
  mbt_avformat_stream_count(self)
}

///|
/// Canonical codec name (`"aac"`, `"h264"`, ...) of stream `index`,
/// or `None` when out of range.
pub fn FormatContext::stream_codec_name(
  self : FormatContext,
  index : Int32,
) -> String? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let name = @utf8.decode_lossy(mbt_avformat_stream_codec_name(self, index))
    if name.is_empty() {
      None
    } else {
      Some(name)
    }
  }
}

///|
/// Stream `index` duration in `AV_TIME_BASE` (microsecond) units, or
/// `None` when unknown/out of range (`AV_NOPTS_VALUE` in libav).
pub fn FormatContext::stream_duration(
  self : FormatContext,
  index : Int32,
) -> Int64? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let d = mbt_avformat_stream_duration(self, index)
    // AV_NOPTS_VALUE == INT64_MIN; any negative duration is unknown here.
    if d < 0L {
      None
    } else {
      Some(d)
    }
  }
}

///|
/// Container duration in microseconds, or `None` when unknown (`-1` in
/// libav means unknown; note a genuine 0 is preserved).
pub fn FormatContext::duration(self : FormatContext) -> Int64? {
  let d = mbt_avformat_duration(self)
  if d < 0L {
    None
  } else {
    Some(d)
  }
}

///|
/// libavcodec id (`AVCodecID`, raw `Int32`) of stream `index`, or
/// `None` when out of range / unparsed (`AV_CODEC_ID_NONE` included).
/// Pair with `@AvCodec.codec_name(id)` for the canonical name.
pub fn FormatContext::stream_codec_id(
  self : FormatContext,
  index : Int32,
) -> Int32? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let id = mbt_avformat_stream_codec_id(self, index)
    if id <= 0 {
      None
    } else {
      Some(id)
    }
  }
}

///|
/// Raw `AVMEDIA_TYPE_*` of stream `index` (see the `AVMEDIA_TYPE_*`
/// consts), or `None` when out of range / unparsed. A genuine
/// `AVMEDIA_TYPE_UNKNOWN` (`-1`) is preserved as `Some(-1)`.
pub fn FormatContext::stream_media_type(
  self : FormatContext,
  index : Int32,
) -> Int32? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let t = mbt_avformat_stream_media_type(self, index)
    // -1000 is glue's internal no-such-stream sentinel only.
    if t == -1000 {
      None
    } else {
      Some(t)
    }
  }
}

///|
/// Index of the best stream of `media_type` (a raw `AVMEDIA_TYPE_*`
/// const) per libav's `av_find_best_stream` heuristics (automatic
/// wanted/related selection), or `None` when no such stream — or no
/// decoder for it — exists. The decoder out-param libav fills is
/// discarded; stream *selection* is this API's whole job.
pub fn FormatContext::find_best_stream(
  self : FormatContext,
  media_type : Int32,
) -> Int32? {
  let idx = mbt_avformat_find_best_stream(self, media_type)
  if idx < 0 {
    None
  } else {
    Some(idx)
  }
}

///|
/// Read the next packet (`av_read_frame`) as an owned
/// `@AvCodec.Packet`, or `None` at end of file: `AVERROR_EOF` is a
/// value here, never raised. Any other negative libav code frees the
/// freshly allocated raw packet and raises `FFmpegError`.
///
/// Raw allocation (`mbt_avcodec_packet_new_raw`) and wrapping
/// (`mbt_avcodec_wrap_packet`) are the AvCodec package's contract;
/// this package only hands the raw packet to `av_read_frame`.
pub fn FormatContext::read_packet(
  self : FormatContext,
) -> @AvCodec.Packet? raise @FfmpegRuntime.FFmpegError {
  let raw = mbt_avcodec_packet_new_raw()
  if raw.is_null() {
    // Allocation failure: AVERROR(ENOMEM). No packet was allocated,
    // so there is nothing to free or wrap.
    raise @FfmpegRuntime.FFmpegError(
      code=-12,
      message=@FfmpegRuntime.error_message(-12),
    )
  }
  let rc = mbt_avformat_read_frame(self, raw)
  if rc >= 0 {
    Some(mbt_avcodec_wrap_packet(raw))
  } else if rc == mbt_avformat_eof_code() {
    mbt_avformat_free_raw_packet(raw)
    None
  } else {
    mbt_avformat_free_raw_packet(raw)
    raise @FfmpegRuntime.FFmpegError(
      code=rc,
      message=@FfmpegRuntime.error_message(rc),
    )
  }
}
