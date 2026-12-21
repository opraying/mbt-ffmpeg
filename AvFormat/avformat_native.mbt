///|
// port-status: accepted
//
// libavformat (`opraying/ffmpeg/AvFormat`) — demux + mux + custom AVIO.
//
// `FormatContext` / `FormatOutputContext` are GC-tracked external-object
// handles: dropping the last MoonBit reference runs the C finalizer
// (Class-A). `close()` is the explicit, idempotent alternative.
// `read_packet` demuxes one `AVPacket` per call: EOF is a value
// (`None`), not a raised error.
//
// In-memory input (`open_input_bytes`) copies the caller `Bytes` into a
// C-owned buffer wrapped by a custom `AVIOContext`. The copy is freed
// on `close()` / finalizer, so the original `Bytes` may be dropped
// immediately after open.
//
// Paths are UTF-8 `Bytes` without interior NUL.

///|
/// GC-tracked handle owning an input `AVFormatContext*`.
pub type FormatContext

///|
/// GC-tracked handle owning an output `AVFormatContext*` (muxer).
pub type FormatOutputContext

///|
#external
priv type NullableFormatContext

///|
#external
priv type NullableFormatOutputContext

///|
#borrow(path, errbuf)
extern "C" fn mbt_avformat_open(
  path : Bytes,
  errbuf : FixedArray[Int32],
) -> NullableFormatContext = "mbt_avformat_open"

///|
#borrow(data, hint, errbuf)
extern "C" fn mbt_avformat_open_bytes(
  data : Bytes,
  hint : Bytes,
  errbuf : FixedArray[Int32],
) -> NullableFormatContext = "mbt_avformat_open_bytes"

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_is_null(p : NullableFormatContext) -> Int32 = "mbt_ffmpeg_is_null"

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_assume_format_context(
  p : NullableFormatContext,
) -> FormatContext = "mbt_ffmpeg_assume_format_context"

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_output_is_null(
  p : NullableFormatOutputContext,
) -> Int32 = "mbt_ffmpeg_is_null"

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_assume_output_context(
  p : NullableFormatOutputContext,
) -> FormatOutputContext = "mbt_ffmpeg_assume_output_context"

///|
fn adopt_format_context(p : NullableFormatContext) -> FormatContext? {
  if mbt_ffmpeg_is_null(p) != 0 {
    None
  } else {
    Some(mbt_ffmpeg_assume_format_context(p))
  }
}

///|
fn adopt_output_context(
  p : NullableFormatOutputContext,
) -> FormatOutputContext? {
  if mbt_ffmpeg_output_is_null(p) != 0 {
    None
  } else {
    Some(mbt_ffmpeg_assume_output_context(p))
  }
}

///|
fn error_from_errbuf(errbuf : FixedArray[Int32]) -> @FfmpegRuntime.FFmpegError {
  let code = errbuf[0]
  let code = if code == 0 { -2 } else { code }
  @FfmpegRuntime.FFmpegError(code~, message=@FfmpegRuntime.error_message(code))
}

///|
extern "C" fn avformat_version() -> UInt32 = "avformat_version"

///|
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
extern "C" fn mbt_avformat_format_name(ctx : FormatContext) -> Bytes = "mbt_avformat_format_name"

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
#borrow(ctx)
extern "C" fn mbt_avformat_stream_codec_id(
  ctx : FormatContext,
  index : Int32,
) -> Int32 = "mbt_avformat_stream_codec_id"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_width(
  ctx : FormatContext,
  index : Int32,
) -> Int32 = "mbt_avformat_stream_width"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_height(
  ctx : FormatContext,
  index : Int32,
) -> Int32 = "mbt_avformat_stream_height"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_media_type(
  ctx : FormatContext,
  index : Int32,
) -> Int32 = "mbt_avformat_stream_media_type"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_time_base_num(
  ctx : FormatContext,
  index : Int32,
) -> Int64 = "mbt_avformat_stream_time_base_num"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_time_base_den(
  ctx : FormatContext,
  index : Int32,
) -> Int64 = "mbt_avformat_stream_time_base_den"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_nb_frames(
  ctx : FormatContext,
  index : Int32,
) -> Int64 = "mbt_avformat_stream_nb_frames"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_avg_frame_rate_num(
  ctx : FormatContext,
  index : Int32,
) -> Int64 = "mbt_avformat_stream_avg_frame_rate_num"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_avg_frame_rate_den(
  ctx : FormatContext,
  index : Int32,
) -> Int64 = "mbt_avformat_stream_avg_frame_rate_den"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_metadata_count(
  ctx : FormatContext,
  index : Int32,
) -> Int32 = "mbt_avformat_stream_metadata_count"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_metadata_key(
  ctx : FormatContext,
  index : Int32,
  n : Int32,
) -> Bytes = "mbt_avformat_stream_metadata_key"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_stream_metadata_value(
  ctx : FormatContext,
  index : Int32,
  n : Int32,
) -> Bytes = "mbt_avformat_stream_metadata_value"

///|
#borrow(ctx, key, foundbuf)
extern "C" fn mbt_avformat_stream_metadata_get(
  ctx : FormatContext,
  index : Int32,
  key : Bytes,
  foundbuf : FixedArray[Int32],
) -> Bytes = "mbt_avformat_stream_metadata_get"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_find_best_stream(
  ctx : FormatContext,
  media_type : Int32,
) -> Int32 = "mbt_avformat_find_best_stream"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_seek_frame(
  ctx : FormatContext,
  stream_index : Int32,
  timestamp : Int64,
  flags : Int32,
) -> Int32 = "mbt_avformat_seek_frame"

///|
#external
priv type RawPacketPtr

///|
#borrow(p)
extern "C" fn mbt_avcodec_packet_is_null(p : RawPacketPtr) -> Int32 = "mbt_avcodec_packet_is_null"

///|
extern "C" fn mbt_avcodec_packet_new_raw() -> RawPacketPtr = "mbt_avcodec_packet_new_raw"

///|
#borrow(raw)
extern "C" fn mbt_avcodec_wrap_packet(raw : RawPacketPtr) -> @AvCodec.Packet = "mbt_avcodec_wrap_packet"

///|
/// AvCodec contract: borrowed raw `AVPacket*` for a Packet handle.
#borrow(pkt)
extern "C" fn mbt_avcodec_packet_ptr(pkt : @AvCodec.Packet) -> RawPacketPtr = "mbt_avcodec_packet_ptr"

///|
#borrow(ctx, raw)
extern "C" fn mbt_avformat_read_frame(
  ctx : FormatContext,
  raw : RawPacketPtr,
) -> Int32 = "mbt_avformat_read_frame"

///|
extern "C" fn mbt_avformat_eof_code() -> Int32 = "mbt_avformat_eof_code"

///|
#borrow(raw)
extern "C" fn mbt_avformat_free_raw_packet(raw : RawPacketPtr) -> Unit = "mbt_avformat_free_raw_packet"

///|
#borrow(path, errbuf)
extern "C" fn mbt_avformat_open_output_path(
  path : Bytes,
  errbuf : FixedArray[Int32],
) -> NullableFormatOutputContext = "mbt_avformat_open_output_path"

///|
#borrow(format_name, errbuf)
extern "C" fn mbt_avformat_open_output_bytes(
  format_name : Bytes,
  errbuf : FixedArray[Int32],
) -> NullableFormatOutputContext = "mbt_avformat_open_output_bytes"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_output_close(ctx : FormatOutputContext) -> Unit = "mbt_avformat_output_close"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_output_stream_count(
  ctx : FormatOutputContext,
) -> Int32 = "mbt_avformat_output_stream_count"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_output_format_name(
  ctx : FormatOutputContext,
) -> Bytes = "mbt_avformat_output_format_name"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_add_stream(
  ctx : FormatOutputContext,
  codec_id : Int32,
) -> Int32 = "mbt_avformat_add_stream"

///|
#borrow(dst, src)
extern "C" fn mbt_avformat_copy_parameters(
  dst : FormatOutputContext,
  dst_index : Int32,
  src : FormatContext,
  src_index : Int32,
) -> Int32 = "mbt_avformat_copy_parameters"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_set_stream_time_base(
  ctx : FormatOutputContext,
  index : Int32,
  num : Int64,
  den : Int64,
) -> Int32 = "mbt_avformat_set_stream_time_base"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_set_stream_audio(
  ctx : FormatOutputContext,
  index : Int32,
  sample_rate : Int32,
  channels : Int32,
) -> Int32 = "mbt_avformat_set_stream_audio"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_set_stream_video(
  ctx : FormatOutputContext,
  index : Int32,
  codec_id : Int32,
  width : Int32,
  height : Int32,
  pix_fmt : Int32,
  time_base_num : Int32,
  time_base_den : Int32,
  bit_rate : Int64,
) -> Int32 = "mbt_avformat_set_stream_video"

///|
#borrow(ctx, data)
extern "C" fn mbt_avformat_set_stream_extradata(
  ctx : FormatOutputContext,
  index : Int32,
  data : Bytes,
) -> Int32 = "mbt_avformat_set_stream_extradata"

///|
#external
priv type RawCodecParametersPtr

///|
#borrow(par)
extern "C" fn mbt_avcodec_parameters_ptr(
  par : @AvCodec.CodecParameters,
) -> RawCodecParametersPtr = "mbt_avcodec_parameters_ptr"

///|
#borrow(ctx, raw)
extern "C" fn mbt_avformat_copy_codec_parameters(
  ctx : FormatOutputContext,
  index : Int32,
  raw : RawCodecParametersPtr,
) -> Int32 = "mbt_avformat_copy_codec_parameters"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_output_stream_width(
  ctx : FormatOutputContext,
  index : Int32,
) -> Int32 = "mbt_avformat_output_stream_width"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_output_stream_height(
  ctx : FormatOutputContext,
  index : Int32,
) -> Int32 = "mbt_avformat_output_stream_height"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_output_stream_time_base_num(
  ctx : FormatOutputContext,
  index : Int32,
) -> Int64 = "mbt_avformat_output_stream_time_base_num"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_output_stream_time_base_den(
  ctx : FormatOutputContext,
  index : Int32,
) -> Int64 = "mbt_avformat_output_stream_time_base_den"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_write_header(ctx : FormatOutputContext) -> Int32 = "mbt_avformat_write_header"

///|
#borrow(ctx, raw)
extern "C" fn mbt_avformat_write_packet(
  ctx : FormatOutputContext,
  raw : RawPacketPtr,
) -> Int32 = "mbt_avformat_write_packet"

///|
#borrow(ctx, raw)
extern "C" fn mbt_avformat_interleaved_write_frame(
  ctx : FormatOutputContext,
  raw : RawPacketPtr,
) -> Int32 = "mbt_avformat_interleaved_write_frame"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_write_trailer(ctx : FormatOutputContext) -> Int32 = "mbt_avformat_write_trailer"

///|
#borrow(ctx, errbuf)
extern "C" fn mbt_avformat_output_finalize(
  ctx : FormatOutputContext,
  errbuf : FixedArray[Int32],
) -> Bytes = "mbt_avformat_output_finalize"

///|
fn finish_open_input(
  opened : FormatContext?,
  errbuf : FixedArray[Int32],
) -> FormatContext raise @FfmpegRuntime.FFmpegError {
  match opened {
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
    None => raise error_from_errbuf(errbuf)
  }
}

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
  finish_open_input(
    adopt_format_context(mbt_avformat_open(path, errbuf)),
    errbuf,
  )
}

///|
/// Open a media buffer for probing via a custom in-memory `AVIOContext`.
///
/// `data` is copied into a C-owned buffer that lives until the context
/// is closed or finalized, so the caller may drop `data` immediately.
/// `format_hint` is an optional libav input-format name (`"wav"`,
/// `"mp3"`, ...); the empty string auto-detects.
pub fn open_input_bytes(
  data : Bytes,
  format_hint~ : String = "",
) -> FormatContext raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  finish_open_input(
    adopt_format_context(
      mbt_avformat_open_bytes(data, @utf8.encode(format_hint), errbuf),
    ),
    errbuf,
  )
}

///|
/// Allocate an output muxer for `path` (`avformat_alloc_output_context2`
/// + `avio_open`). The container is guessed from the path extension.
pub fn open_output_path(
  path : Bytes,
) -> FormatOutputContext raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  match adopt_output_context(mbt_avformat_open_output_path(path, errbuf)) {
    Some(ctx) => ctx
    None => raise error_from_errbuf(errbuf)
  }
}

///|
/// Allocate an in-memory muxer for `format_name` (`"wav"`, `"nut"`,
/// ...). After `write_header` / packets / `write_trailer`, `finalize`
/// returns the muxed container as `Bytes`.
pub fn open_output_bytes(
  format_name : String,
) -> FormatOutputContext raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  match
    adopt_output_context(
      mbt_avformat_open_output_bytes(@utf8.encode(format_name), errbuf),
    ) {
    Some(ctx) => ctx
    None => raise error_from_errbuf(errbuf)
  }
}

///|
/// Explicit, idempotent close; see the type doc. After `close`, probing
/// accessors behave as on an empty context (0 streams, no durations).
pub fn FormatContext::close(self : FormatContext) -> Unit {
  let id = mbt_avformat_custom_io_id(self)
  mbt_avformat_close(self)
  if id > 0 {
    custom_io_table.remove(id)
  }
}

///|
/// Number of streams discovered by `find_stream_info`.
pub fn FormatContext::stream_count(self : FormatContext) -> Int32 {
  mbt_avformat_stream_count(self)
}

///|
/// Short name of the input format (`"wav"`, `"mov"`, ...), or `None`
/// when the context is closed / unparsed.
pub fn FormatContext::format_name(self : FormatContext) -> String? {
  let name = @utf8.decode_lossy(mbt_avformat_format_name(self))
  if name.is_empty() {
    None
  } else {
    Some(name)
  }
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
/// Stream `index` duration in stream time-base units, or `None` when
/// unknown/out of range (`AV_NOPTS_VALUE` in libav).
pub fn FormatContext::stream_duration(
  self : FormatContext,
  index : Int32,
) -> Int64? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let d = mbt_avformat_stream_duration(self, index)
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
/// Coded width of stream `index` (`codecpar->width`), or `None` when
/// out of range / unset.
pub fn FormatContext::stream_width(
  self : FormatContext,
  index : Int32,
) -> Int32? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let w = mbt_avformat_stream_width(self, index)
    if w <= 0 {
      None
    } else {
      Some(w)
    }
  }
}

///|
/// Coded height of stream `index` (`codecpar->height`), or `None` when
/// out of range / unset.
pub fn FormatContext::stream_height(
  self : FormatContext,
  index : Int32,
) -> Int32? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let h = mbt_avformat_stream_height(self, index)
    if h <= 0 {
      None
    } else {
      Some(h)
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
    if t == -1000 {
      None
    } else {
      Some(t)
    }
  }
}

///|
/// Stream `index` time base (`AVStream.time_base`), or `None` when out
/// of range or `den == 0`.
pub fn FormatContext::stream_time_base(
  self : FormatContext,
  index : Int32,
) -> @AvUtil.Rational? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let den = mbt_avformat_stream_time_base_den(self, index)
    if den == 0L {
      None
    } else {
      Some(
        @AvUtil.Rational::new(
          mbt_avformat_stream_time_base_num(self, index),
          den,
        ),
      )
    }
  }
}

///|
/// `AVStream.nb_frames` of stream `index`, or `None` when unknown (0)
/// or out of range.
pub fn FormatContext::stream_nb_frames(
  self : FormatContext,
  index : Int32,
) -> Int64? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let n = mbt_avformat_stream_nb_frames(self, index)
    if n <= 0L {
      None
    } else {
      Some(n)
    }
  }
}

///|
/// `AVStream.avg_frame_rate` of stream `index`, or `None` when out of
/// range or `den == 0`.
pub fn FormatContext::stream_avg_frame_rate(
  self : FormatContext,
  index : Int32,
) -> @AvUtil.Rational? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let den = mbt_avformat_stream_avg_frame_rate_den(self, index)
    if den == 0L {
      None
    } else {
      Some(
        @AvUtil.Rational::new(
          mbt_avformat_stream_avg_frame_rate_num(self, index),
          den,
        ),
      )
    }
  }
}

///|
/// Look up one stream-metadata entry (`AVStream.metadata`).
pub fn FormatContext::stream_metadata_get(
  self : FormatContext,
  index : Int32,
  key : String,
) -> String? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let foundbuf : FixedArray[Int32] = FixedArray::make(1, 0)
    let value = mbt_avformat_stream_metadata_get(
      self,
      index,
      @utf8.encode(key),
      foundbuf,
    )
    if foundbuf[0] != 0 {
      Some(@utf8.decode_lossy(value))
    } else {
      None
    }
  }
}

///|
/// Copy stream `index` metadata into a fresh `@AvUtil.Dictionary`
/// (owned; empty when out of range or the stream has no tags).
pub fn FormatContext::stream_metadata(
  self : FormatContext,
  index : Int32,
) -> @AvUtil.Dictionary {
  let dict = @AvUtil.Dictionary::new()
  if index < 0 || index >= self.stream_count() {
    return dict
  }
  let n = mbt_avformat_stream_metadata_count(self, index)
  for i in 0..<n {
    let key = @utf8.decode_lossy(
      mbt_avformat_stream_metadata_key(self, index, i),
    )
    let value = @utf8.decode_lossy(
      mbt_avformat_stream_metadata_value(self, index, i),
    )
    if !key.is_empty() {
      dict.set(key, value) catch {
        e => ignore(e)
      }
    }
  }
  dict
}

///|
/// Index of the best stream of `media_type` (a raw `AVMEDIA_TYPE_*`
/// const) per libav's `av_find_best_stream` heuristics, or `None` when
/// no such stream — or no decoder for it — exists.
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
/// Seek stream `stream_index` to `timestamp` (`av_seek_frame`). Pass
/// `-1` for `stream_index` to use `AV_TIME_BASE` units. `flags` is an
/// `AVSEEK_FLAG_*` bitfield. Raises `FFmpegError` on failure.
pub fn FormatContext::seek_frame(
  self : FormatContext,
  stream_index : Int32,
  timestamp : Int64,
  flags : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avformat_seek_frame(self, stream_index, timestamp, flags),
  )
}

///|
/// Read the next packet (`av_read_frame`) as an owned
/// `@AvCodec.Packet`, or `None` at end of file: `AVERROR_EOF` is a
/// value here, never raised.
pub fn FormatContext::read_packet(
  self : FormatContext,
) -> @AvCodec.Packet? raise @FfmpegRuntime.FFmpegError {
  let raw = mbt_avcodec_packet_new_raw()
  if mbt_avcodec_packet_is_null(raw) != 0 {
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

///|
/// Explicit, idempotent close of an output context. If a header was
/// written and a trailer was not, the trailer is flushed first.
pub fn FormatOutputContext::close(self : FormatOutputContext) -> Unit {
  let id = mbt_avformat_output_custom_io_id(self)
  mbt_avformat_output_close(self)
  if id > 0 {
    custom_io_table.remove(id)
  }
}

///|
/// Number of streams added to this muxer.
pub fn FormatOutputContext::stream_count(self : FormatOutputContext) -> Int32 {
  mbt_avformat_output_stream_count(self)
}

///|
/// Short name of the output format (`"wav"`, ...), or `None` when closed.
pub fn FormatOutputContext::format_name(self : FormatOutputContext) -> String? {
  let name = @utf8.decode_lossy(mbt_avformat_output_format_name(self))
  if name.is_empty() {
    None
  } else {
    Some(name)
  }
}

///|
/// Append a stream with `codec_id` (`avformat_new_stream`). Returns the
/// new stream index.
pub fn FormatOutputContext::add_stream(
  self : FormatOutputContext,
  codec_id : Int32,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  let idx = mbt_avformat_add_stream(self, codec_id)
  if idx < 0 {
    raise @FfmpegRuntime.FFmpegError(
      code=idx,
      message=@FfmpegRuntime.error_message(idx),
    )
  }
  idx
}

///|
/// Copy `AVCodecParameters` + time base + avg frame rate from input
/// stream `src_index` onto output stream `dst_index`.
pub fn FormatOutputContext::copy_parameters_from(
  self : FormatOutputContext,
  dst_index : Int32,
  src : FormatContext,
  src_index : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avformat_copy_parameters(self, dst_index, src, src_index),
  )
}

///|
/// Set output stream `index` time base.
pub fn FormatOutputContext::set_stream_time_base(
  self : FormatOutputContext,
  index : Int32,
  time_base : @AvUtil.Rational,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avformat_set_stream_time_base(self, index, time_base.num, time_base.den),
  )
}

///|
/// Set output stream `index` audio sample rate / channel count (and,
/// for `pcm_s16le`, packed S16 codecpar fields + time base).
pub fn FormatOutputContext::set_stream_audio(
  self : FormatOutputContext,
  index : Int32,
  sample_rate : Int32,
  channels : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avformat_set_stream_audio(self, index, sample_rate, channels),
  )
}

///|
/// Set output stream `index` video codecpar (`codec_id`, coded
/// width/height, pixel format) and stream time base. `bit_rate` of `0`
/// leaves the field unset. Raises `FFmpegError(EINVAL)` when the
/// context is closed, `index` is out of range, or dimensions / time
/// base are not positive.
pub fn FormatOutputContext::set_stream_video(
  self : FormatOutputContext,
  index : Int32,
  codec_id : Int32,
  width : Int32,
  height : Int32,
  pix_fmt : Int32,
  time_base_num : Int32,
  time_base_den : Int32,
  bit_rate~ : Int64 = 0L,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avformat_set_stream_video(
      self, index, codec_id, width, height, pix_fmt, time_base_num, time_base_den,
      bit_rate,
    ),
  )
}

///|
/// Replace stream `index` extradata (`codecpar->extradata`). Empty
/// `data` clears extradata. Used for MPEG-4 VOL / H.264 SPS/PPS when
/// muxing without copying a full `CodecParameters` blob.
pub fn FormatOutputContext::set_stream_extradata(
  self : FormatOutputContext,
  index : Int32,
  data : Bytes,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avformat_set_stream_extradata(self, index, data))
}

///|
/// Copy `@AvCodec.CodecParameters` onto output stream `index`
/// (`avcodec_parameters_copy`), including extradata.
pub fn FormatOutputContext::copy_codec_parameters(
  self : FormatOutputContext,
  index : Int32,
  params : @AvCodec.CodecParameters,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avformat_copy_codec_parameters(
      self,
      index,
      mbt_avcodec_parameters_ptr(params),
    ),
  )
}

///|
/// Fill stream `index` from an opened `@AvCodec.CodecContext`
/// (`avcodec_parameters_from_context` + stream time base). Typical
/// encode-then-mux path: open the encoder, then copy.
pub fn FormatOutputContext::copy_stream_parameters_from_context(
  self : FormatOutputContext,
  index : Int32,
  codec_ctx : @AvCodec.CodecContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let par = codec_ctx.parameters_from_context()
  self.copy_codec_parameters(index, par)
  self.set_stream_time_base(index, codec_ctx.time_base())
  par.close()
}

///|
/// Alias of `copy_codec_parameters`.
pub fn FormatOutputContext::set_stream_codec_parameters(
  self : FormatOutputContext,
  index : Int32,
  params : @AvCodec.CodecParameters,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.copy_codec_parameters(index, params)
}

///|
/// Coded width of output stream `index`, or `None` when out of range /
/// unset.
pub fn FormatOutputContext::stream_width(
  self : FormatOutputContext,
  index : Int32,
) -> Int32? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let w = mbt_avformat_output_stream_width(self, index)
    if w <= 0 {
      None
    } else {
      Some(w)
    }
  }
}

///|
/// Coded height of output stream `index`, or `None` when out of range /
/// unset.
pub fn FormatOutputContext::stream_height(
  self : FormatOutputContext,
  index : Int32,
) -> Int32? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let h = mbt_avformat_output_stream_height(self, index)
    if h <= 0 {
      None
    } else {
      Some(h)
    }
  }
}

///|
/// Time base of output stream `index`, or `None` when out of range /
/// the denominator is 0.
pub fn FormatOutputContext::stream_time_base(
  self : FormatOutputContext,
  index : Int32,
) -> @AvUtil.Rational? {
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let den = mbt_avformat_output_stream_time_base_den(self, index)
    if den == 0L {
      None
    } else {
      Some(
        @AvUtil.Rational::new(
          mbt_avformat_output_stream_time_base_num(self, index),
          den,
        ),
      )
    }
  }
}

///|
/// Write the container header (`avformat_write_header`). Idempotent if
/// the header was already written successfully.
pub fn FormatOutputContext::write_header(
  self : FormatOutputContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avformat_write_header(self))
}

///|
/// Write one packet (`av_write_frame`). The packet is borrowed.
pub fn FormatOutputContext::write_packet(
  self : FormatOutputContext,
  pkt : @AvCodec.Packet,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avformat_write_packet(self, mbt_avcodec_packet_ptr(pkt)),
  )
}

///|
/// Write one packet with interleaving (`av_interleaved_write_frame`).
/// The packet is borrowed (cloned on the C side so libav's unref does
/// not empty the MoonBit handle).
pub fn FormatOutputContext::interleaved_write_frame(
  self : FormatOutputContext,
  pkt : @AvCodec.Packet,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avformat_interleaved_write_frame(self, mbt_avcodec_packet_ptr(pkt)),
  )
}

///|
/// Write the container trailer (`av_write_trailer`). Idempotent if the
/// trailer was already written successfully.
pub fn FormatOutputContext::write_trailer(
  self : FormatOutputContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avformat_write_trailer(self))
}

///|
/// Flush the trailer if needed and collect the muxed container. For
/// `open_output_bytes` this returns the in-memory Bytes; for a path
/// muxer it closes the file and returns empty Bytes. The context is
/// closed (subsequent use is `EINVAL`).
pub fn FormatOutputContext::finalize(
  self : FormatOutputContext,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  let data = mbt_avformat_output_finalize(self, errbuf)
  if errbuf[0] < 0 {
    raise error_from_errbuf(errbuf)
  }
  data
}

///|
#borrow(ctx)
extern "C" fn mbt_avformat_set_timeout_ms(
  ctx : FormatContext,
  timeout_ms : Int64,
) -> Int32 = "mbt_avformat_set_timeout_ms"

///|
#borrow(path, format_name, errbuf)
extern "C" fn mbt_avformat_open_output_path_fmt(
  path : Bytes,
  format_name : Bytes,
  errbuf : FixedArray[Int32],
) -> NullableFormatOutputContext = "mbt_avformat_open_output_path_fmt"

///|
/// Open a media file/URL (`avformat_open_input` + `find_stream_info`).
/// `path` is a UTF-8 string without an interior NUL.
pub fn FormatContext::open_path(
  path : String,
) -> FormatContext raise @FfmpegRuntime.FFmpegError {
  open_input(@utf8.encode(path))
}

///|
/// Open a muxer at `path`. Empty `format_name` guesses the container from
/// the path extension (`avformat_alloc_output_context2` + `avio_open`).
pub fn FormatOutputContext::open_path(
  path : String,
  format_name~ : String = "",
) -> FormatOutputContext raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  match
    adopt_output_context(
      mbt_avformat_open_output_path_fmt(
        @utf8.encode(path),
        @utf8.encode(format_name),
        errbuf,
      ),
    ) {
    Some(ctx) => ctx
    None => raise error_from_errbuf(errbuf)
  }
}

///|
/// Install `AVIOInterruptCB` so blocking reads abort after `timeout_ms`
/// milliseconds. `0` disables the timer. The clock restarts at the
/// beginning of each `read_packet` / `seek_frame`.
pub fn FormatContext::set_timeout_ms(
  self : FormatContext,
  timeout_ms : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avformat_set_timeout_ms(self, timeout_ms))
}

///|
#borrow(ctx, key, value)
extern "C" fn mbt_avformat_output_set_metadata(
  ctx : FormatOutputContext,
  key : Bytes,
  value : Bytes,
) -> Int32 = "mbt_avformat_output_set_metadata"

///|
#borrow(ctx, key, value)
extern "C" fn mbt_avformat_output_set_stream_metadata(
  ctx : FormatOutputContext,
  index : Int32,
  key : Bytes,
  value : Bytes,
) -> Int32 = "mbt_avformat_output_set_stream_metadata"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_metadata_count(ctx : FormatContext) -> Int32 = "mbt_avformat_metadata_count"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_metadata_key(
  ctx : FormatContext,
  n : Int32,
) -> Bytes = "mbt_avformat_metadata_key"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_metadata_value(
  ctx : FormatContext,
  n : Int32,
) -> Bytes = "mbt_avformat_metadata_value"

///|
#borrow(ctx, key, foundbuf)
extern "C" fn mbt_avformat_metadata_get(
  ctx : FormatContext,
  key : Bytes,
  foundbuf : FixedArray[Int32],
) -> Bytes = "mbt_avformat_metadata_get"

///|
/// Set one container-level metadata tag (`AVFormatContext.metadata`) on a
/// muxer. Call before `write_header`; which tags survive depends on the
/// container (MP4/Matroska/WAV keep `title`, ...).
pub fn FormatOutputContext::set_metadata(
  self : FormatOutputContext,
  key : String,
  value : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avformat_output_set_metadata(
      self,
      @utf8.encode(key),
      @utf8.encode(value),
    ),
  )
}

///|
/// Set one stream-level metadata tag (`AVStream.metadata`) on muxer
/// stream `index`. Call before `write_header`.
pub fn FormatOutputContext::set_stream_metadata(
  self : FormatOutputContext,
  index : Int32,
  key : String,
  value : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avformat_output_set_stream_metadata(
      self,
      index,
      @utf8.encode(key),
      @utf8.encode(value),
    ),
  )
}

///|
/// Write every entry of `dict` as container-level metadata. `dict` stays
/// owned by the caller (close it yourself).
pub fn FormatOutputContext::set_metadata_dict(
  self : FormatOutputContext,
  dict : @AvUtil.Dictionary,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  for entry in dict.entries() {
    self.set_metadata(entry.0, entry.1)
  }
}

///|
/// Write every entry of `dict` as stream-level metadata on stream `index`.
pub fn FormatOutputContext::set_stream_metadata_dict(
  self : FormatOutputContext,
  index : Int32,
  dict : @AvUtil.Dictionary,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  for entry in dict.entries() {
    self.set_stream_metadata(index, entry.0, entry.1)
  }
}

///|
/// Look up one container-level metadata entry (`AVFormatContext.metadata`).
pub fn FormatContext::metadata_get(
  self : FormatContext,
  key : String,
) -> String? {
  let foundbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  let value = mbt_avformat_metadata_get(self, @utf8.encode(key), foundbuf)
  if foundbuf[0] != 0 {
    Some(@utf8.decode_lossy(value))
  } else {
    None
  }
}

///|
/// Copy container-level metadata into a fresh `@AvUtil.Dictionary` (owned).
pub fn FormatContext::metadata(self : FormatContext) -> @AvUtil.Dictionary {
  let dict = @AvUtil.Dictionary::new()
  let n = mbt_avformat_metadata_count(self)
  for i in 0..<n {
    let key = @utf8.decode_lossy(mbt_avformat_metadata_key(self, i))
    let value = @utf8.decode_lossy(mbt_avformat_metadata_value(self, i))
    if !key.is_empty() {
      dict.set(key, value) catch {
        e => ignore(e)
      }
    }
  }
  dict
}

///|
#borrow(ctx)
extern "C" fn mbt_avformat_chapter_count(ctx : FormatContext) -> Int32 = "mbt_avformat_chapter_count"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_chapter_id(
  ctx : FormatContext,
  index : Int32,
) -> Int64 = "mbt_avformat_chapter_id"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_chapter_tb_num(
  ctx : FormatContext,
  index : Int32,
) -> Int32 = "mbt_avformat_chapter_tb_num"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_chapter_tb_den(
  ctx : FormatContext,
  index : Int32,
) -> Int32 = "mbt_avformat_chapter_tb_den"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_chapter_start(
  ctx : FormatContext,
  index : Int32,
) -> Int64 = "mbt_avformat_chapter_start"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_chapter_end(
  ctx : FormatContext,
  index : Int32,
) -> Int64 = "mbt_avformat_chapter_end"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_chapter_metadata_count(
  ctx : FormatContext,
  index : Int32,
) -> Int32 = "mbt_avformat_chapter_metadata_count"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_chapter_metadata_key(
  ctx : FormatContext,
  index : Int32,
  n : Int32,
) -> Bytes = "mbt_avformat_chapter_metadata_key"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_chapter_metadata_value(
  ctx : FormatContext,
  index : Int32,
  n : Int32,
) -> Bytes = "mbt_avformat_chapter_metadata_value"

///|
#borrow(ctx, title)
extern "C" fn mbt_avformat_output_add_chapter(
  ctx : FormatOutputContext,
  id : Int64,
  tb_num : Int32,
  tb_den : Int32,
  start : Int64,
  end : Int64,
  title : Bytes,
) -> Int32 = "mbt_avformat_output_add_chapter"

///|
/// Read all container chapters (AVFormatContext.chapters).
pub fn FormatContext::chapters(self : FormatContext) -> Array[Chapter] {
  let n = mbt_avformat_chapter_count(self)
  let out : Array[Chapter] = []
  for i = 0; i < n; i = i + 1 {
    let id = mbt_avformat_chapter_id(self, i)
    let tb_num = mbt_avformat_chapter_tb_num(self, i)
    let tb_den = mbt_avformat_chapter_tb_den(self, i)
    let start = mbt_avformat_chapter_start(self, i)
    let end = mbt_avformat_chapter_end(self, i)
    let mcnt = mbt_avformat_chapter_metadata_count(self, i)
    let meta : Array[(String, String)] = []
    for j = 0; j < mcnt; j = j + 1 {
      let k = @utf8.decode_lossy(mbt_avformat_chapter_metadata_key(self, i, j))
      let v = @utf8.decode_lossy(
        mbt_avformat_chapter_metadata_value(self, i, j),
      )
      meta.push((k, v))
    }
    out.push({
      id,
      time_base: @AvUtil.Rational::new(tb_num.to_int64(), tb_den.to_int64()),
      start,
      end,
      metadata: meta,
    })
  }
  out
}

///|
/// Add a chapter to this muxer before write_header.
pub fn FormatOutputContext::add_chapter(
  self : FormatOutputContext,
  id : Int64,
  time_base : @AvUtil.Rational,
  start : Int64,
  end : Int64,
  title~ : String = "",
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avformat_output_add_chapter(
      self,
      id,
      time_base.num.to_int(),
      time_base.den.to_int(),
      start,
      end,
      @utf8.encode(title),
    ),
  )
}

///|
priv struct CustomIoEntry {
  read_cb : ((Int32) -> Bytes)?
  write_cb : ((Bytes) -> Int32)?
  seek_cb : ((Int64, Int32) -> Int64)?
}

///|
let custom_io_table : Map[Int32, CustomIoEntry] = Map([])

///|
let custom_io_next_id : Ref[Int32] = { val: 1, }

///|
let custom_io_registered : Ref[Bool] = { val: false, }

///|
extern "C" fn mbt_avformat_register_io_callbacks(
  read_fn : FuncRef[(Int32, Int32) -> Bytes],
  write_fn : FuncRef[(Int32, Bytes) -> Int32],
  seek_fn : FuncRef[(Int32, Int64, Int32) -> Int64],
) -> Unit = "mbt_avformat_register_io_callbacks"

///|
#borrow(format_name, errbuf)
extern "C" fn mbt_avformat_open_custom_io(
  io_id : Int32,
  has_seek : Int32,
  format_name : Bytes,
  buffer_size : Int32,
  errbuf : FixedArray[Int32],
) -> NullableFormatContext = "mbt_avformat_open_custom_io"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_custom_io_id(ctx : FormatContext) -> Int32 = "mbt_avformat_custom_io_id"

///|
#borrow(format_name, errbuf)
extern "C" fn mbt_avformat_open_output_custom_io(
  format_name : Bytes,
  io_id : Int32,
  has_seek : Int32,
  buffer_size : Int32,
  errbuf : FixedArray[Int32],
) -> NullableFormatOutputContext = "mbt_avformat_open_output_custom_io"

///|
#borrow(ctx)
extern "C" fn mbt_avformat_output_custom_io_id(
  ctx : FormatOutputContext,
) -> Int32 = "mbt_avformat_output_custom_io_id"

///|
fn ensure_custom_io_registered() -> Unit {
  if !custom_io_registered.val {
    mbt_avformat_register_io_callbacks(
      fn(io_id, max_bytes) {
        match custom_io_table.get(io_id) {
          Some({ read_cb: Some(cb), .. }) => cb(max_bytes)
          _ => b""
        }
      },
      fn(io_id, chunk) {
        match custom_io_table.get(io_id) {
          Some({ write_cb: Some(cb), .. }) => cb(chunk)
          _ => @FfmpegRuntime.averror_einval()
        }
      },
      fn(io_id, offset, whence) {
        match custom_io_table.get(io_id) {
          Some({ seek_cb: Some(cb), .. }) => cb(offset, whence)
          _ => @FfmpegRuntime.averror_enosys().to_int64()
        }
      },
    )
    custom_io_registered.val = true
  }
}

///|
/// Open a demuxer backed by user-provided streaming read (and optional seek) callbacks.
pub fn FormatContext::open_custom_io(
  read_cb : (Int32) -> Bytes,
  seek_cb? : (Int64, Int32) -> Int64,
  format_name~ : String = "",
  buffer_size~ : Int32 = 32768,
) -> FormatContext raise @FfmpegRuntime.FFmpegError {
  ensure_custom_io_registered()
  let io_id = custom_io_next_id.val
  custom_io_next_id.val = io_id + 1
  custom_io_table[io_id] = { read_cb: Some(read_cb), write_cb: None, seek_cb, }
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  let has_seek = match seek_cb {
    Some(_) => 1
    None => 0
  }
  let p = mbt_avformat_open_custom_io(
    io_id,
    has_seek,
    @utf8.encode(format_name),
    buffer_size,
    errbuf,
  )
  if mbt_ffmpeg_is_null(p) != 0 {
    custom_io_table.remove(io_id)
    let code = if errbuf[0] < 0 {
      errbuf[0]
    } else {
      @FfmpegRuntime.averror_einval()
    }
    raise @FfmpegRuntime.FFmpegError(code~, message=@AvUtil.error_message(code))
  }
  mbt_ffmpeg_assume_format_context(p)
}

///|
/// Open a muxer backed by user-provided streaming write (and optional seek) callbacks.
pub fn FormatOutputContext::open_custom_io(
  format_name : String,
  write_cb : (Bytes) -> Int32,
  seek_cb? : (Int64, Int32) -> Int64,
  buffer_size~ : Int32 = 32768,
) -> FormatOutputContext raise @FfmpegRuntime.FFmpegError {
  ensure_custom_io_registered()
  let io_id = custom_io_next_id.val
  custom_io_next_id.val = io_id + 1
  custom_io_table[io_id] = { read_cb: None, write_cb: Some(write_cb), seek_cb, }
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  let has_seek = match seek_cb {
    Some(_) => 1
    None => 0
  }
  let p = mbt_avformat_open_output_custom_io(
    @utf8.encode(format_name),
    io_id,
    has_seek,
    buffer_size,
    errbuf,
  )
  if mbt_ffmpeg_output_is_null(p) != 0 {
    custom_io_table.remove(io_id)
    let code = if errbuf[0] < 0 {
      errbuf[0]
    } else {
      @FfmpegRuntime.averror_einval()
    }
    raise @FfmpegRuntime.FFmpegError(code~, message=@AvUtil.error_message(code))
  }
  mbt_ffmpeg_assume_output_context(p)
}
