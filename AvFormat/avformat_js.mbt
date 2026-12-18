///|
// JS/Wasm backend for opraying/ffmpeg/AvFormat.
//
// C-backed operations talk to `globalThis.__mbt_ffmpeg_wasm` via
// `@FfmpegRuntime.wasm_call*` / `wasm_alloc_bytes`. The shipped Wasm
// module currently exports `mbt_wasm_avformat_version` and
// `mbt_wasm_probe_buffer` (used by `open_input_bytes`); live demux /
// mux / seek handles are not yet in `wasm/mbt_ffmpeg_wasm.c`, so those
// APIs raise `FFmpegError::not_initialized` even when the bridge is
// loaded. Path `open_input` is not available on the JS target — use
// `open_input_bytes`.

///|
fn avformat_version() -> UInt32 {
  if @FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.wasm_call0("mbt_wasm_avformat_version").reinterpret_as_uint()
  } else {
    0U
  }
}

///|
fn require_wasm(op : String) -> Unit raise @FfmpegRuntime.FFmpegError {
  if !@FfmpegRuntime.is_wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized(op)
  }
}

///|
pub struct FormatContext {
  priv mut closed : Bool
  priv mut probed_streams : Int32
}

///|
pub struct FormatOutputContext {
  priv mut closed : Bool
}

///|
pub fn open_input(
  _path : Bytes,
) -> FormatContext raise @FfmpegRuntime.FFmpegError {
  raise @FfmpegRuntime.FFmpegError::not_initialized("AvFormat::open_input")
}

///|
pub fn open_input_bytes(
  data : Bytes,
  format_hint~ : String = "",
) -> FormatContext raise @FfmpegRuntime.FFmpegError {
  let _ = format_hint
  require_wasm("AvFormat::open_input_bytes")
  if data.length() == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let ptr = @FfmpegRuntime.wasm_alloc_bytes(data)
  if ptr == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  let rc = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_probe_buffer",
    ptr,
    data.length(),
  )
  @FfmpegRuntime.wasm_free(ptr)
  if rc < 0 {
    @FfmpegRuntime.check(rc)
  }
  { closed: false, probed_streams: rc, }
}

///|
pub fn open_output_path(
  _path : Bytes,
) -> FormatOutputContext raise @FfmpegRuntime.FFmpegError {
  // Construct so the type is inhabited on js; there is no path-mux wasm
  // export yet, so callers still get NotInitialized.
  let ctx : FormatOutputContext = { closed: false, }
  ctx.close()
  raise @FfmpegRuntime.FFmpegError::not_initialized(
    "AvFormat::open_output_path",
  )
}

///|
pub fn open_output_bytes(
  _format_name : String,
) -> FormatOutputContext raise @FfmpegRuntime.FFmpegError {
  let ctx : FormatOutputContext = { closed: false, }
  ctx.close()
  raise @FfmpegRuntime.FFmpegError::not_initialized(
    "AvFormat::open_output_bytes",
  )
}

///|
pub fn FormatContext::close(self : FormatContext) -> Unit {
  self.closed = true
  self.probed_streams = 0
}

///|
pub fn FormatContext::stream_count(self : FormatContext) -> Int32 {
  if self.closed {
    0
  } else {
    self.probed_streams
  }
}

///|
pub fn FormatContext::format_name(self : FormatContext) -> String? {
  let _ = self
  None
}

///|
pub fn FormatContext::stream_codec_name(
  self : FormatContext,
  _index : Int32,
) -> String? {
  let _ = self
  None
}

///|
pub fn FormatContext::stream_codec_id(
  self : FormatContext,
  _index : Int32,
) -> Int32? {
  let _ = self
  None
}

///|
pub fn FormatContext::stream_media_type(
  self : FormatContext,
  _index : Int32,
) -> Int32? {
  let _ = self
  None
}

///|
pub fn FormatContext::stream_duration(
  self : FormatContext,
  _index : Int32,
) -> Int64? {
  let _ = self
  None
}

///|
pub fn FormatContext::duration(self : FormatContext) -> Int64? {
  let _ = self
  None
}

///|
pub fn FormatContext::stream_time_base(
  self : FormatContext,
  _index : Int32,
) -> @AvUtil.Rational? {
  let _ = self
  None
}

///|
pub fn FormatContext::stream_nb_frames(
  self : FormatContext,
  _index : Int32,
) -> Int64? {
  let _ = self
  None
}

///|
pub fn FormatContext::stream_avg_frame_rate(
  self : FormatContext,
  _index : Int32,
) -> @AvUtil.Rational? {
  let _ = self
  None
}

///|
pub fn FormatContext::stream_metadata_get(
  self : FormatContext,
  _index : Int32,
  _key : String,
) -> String? {
  let _ = self
  None
}

///|
pub fn FormatContext::stream_metadata(
  self : FormatContext,
  _index : Int32,
) -> @AvUtil.Dictionary {
  let _ = self
  @AvUtil.Dictionary::new()
}

///|
pub fn FormatContext::find_best_stream(
  self : FormatContext,
  _media_type : Int32,
) -> Int32? {
  let _ = self
  None
}

///|
pub fn FormatContext::seek_frame(
  self : FormatContext,
  _stream_index : Int32,
  _timestamp : Int64,
  _flags : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let _ = self
  raise @FfmpegRuntime.FFmpegError::not_initialized("AvFormat::seek_frame")
}

///|
pub fn FormatContext::read_packet(
  self : FormatContext,
) -> @AvCodec.Packet? raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    return None
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("AvFormat::read_packet")
}

///|
pub fn FormatOutputContext::close(self : FormatOutputContext) -> Unit {
  self.closed = true
}

///|
pub fn FormatOutputContext::stream_count(self : FormatOutputContext) -> Int32 {
  if self.closed {
    0
  } else {
    0
  }
}

///|
pub fn FormatOutputContext::format_name(self : FormatOutputContext) -> String? {
  let _ = self
  None
}

///|
pub fn FormatOutputContext::add_stream(
  self : FormatOutputContext,
  _codec_id : Int32,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("AvFormat::add_stream")
}

///|
pub fn FormatOutputContext::copy_parameters_from(
  self : FormatOutputContext,
  _dst_index : Int32,
  _src : FormatContext,
  _src_index : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized(
    "AvFormat::copy_parameters_from",
  )
}

///|
pub fn FormatOutputContext::set_stream_time_base(
  self : FormatOutputContext,
  _index : Int32,
  _time_base : @AvUtil.Rational,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized(
    "AvFormat::set_stream_time_base",
  )
}

///|
pub fn FormatOutputContext::set_stream_audio(
  self : FormatOutputContext,
  _index : Int32,
  _sample_rate : Int32,
  _channels : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized(
    "AvFormat::set_stream_audio",
  )
}

///|
pub fn FormatOutputContext::write_header(
  self : FormatOutputContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("AvFormat::write_header")
}

///|
pub fn FormatOutputContext::write_packet(
  self : FormatOutputContext,
  _pkt : @AvCodec.Packet,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("AvFormat::write_packet")
}

///|
pub fn FormatOutputContext::interleaved_write_frame(
  self : FormatOutputContext,
  _pkt : @AvCodec.Packet,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized(
    "AvFormat::interleaved_write_frame",
  )
}

///|
pub fn FormatOutputContext::write_trailer(
  self : FormatOutputContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("AvFormat::write_trailer")
}

///|
pub fn FormatOutputContext::finalize(
  self : FormatOutputContext,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("AvFormat::finalize")
}
