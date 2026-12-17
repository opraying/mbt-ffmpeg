///|
// port-status: smoke
//
// libavformat (`opraying/ffmpeg/AvFormat`) — day-one probe slice.
//
// `FormatContext` is a GC-tracked external-object handle: dropping the
// last MoonBit reference runs the C finalizer, which calls
// `avformat_close_input` (Class-A finalizer — direct, non-blocking).
// `close()` is the explicit, idempotent alternative. Packet reading
// (`av_read_frame`), stream discovery, and muxing land in the AvFormat
// port milestone (docs/PORTING.md).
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
