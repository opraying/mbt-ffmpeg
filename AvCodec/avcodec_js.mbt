///|
// JS/Wasm backend for opraying/ffmpeg/AvCodec.

///|
fn avcodec_version() -> UInt32 {
  if @FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.wasm_call0("mbt_wasm_avcodec_version").reinterpret_as_uint()
  } else {
    0U
  }
}

///|
pub fn codec_name(codec_id : Int32) -> String {
  if codec_id == AV_CODEC_ID_PCM_S16LE {
    "pcm_s16le"
  } else if codec_id == AV_CODEC_ID_AAC {
    "aac"
  } else if codec_id == AV_CODEC_ID_NONE {
    "none"
  } else {
    "unknown"
  }
}

///|
pub fn decoder_exists(name : Bytes) -> Bool {
  find_decoder_by_name(name) is Some(_)
}

///|
pub struct Codec {
  priv id : Int32
  priv name : String
}

///|
pub fn find_decoder(codec_id : Int32) -> Codec? {
  if !@FfmpegRuntime.is_wasm_ready() {
    return None
  }
  let rc = @FfmpegRuntime.wasm_call1("mbt_wasm_avcodec_find_decoder", codec_id)
  if rc == 0 {
    None
  } else {
    Some({ id: codec_id, name: codec_name(codec_id), })
  }
}

///|
pub fn find_decoder_by_name(name : Bytes) -> Codec? {
  if !@FfmpegRuntime.is_wasm_ready() {
    return None
  }
  let ptr = @FfmpegRuntime.wasm_alloc_bytes(name)
  if ptr == 0 {
    return None
  }
  let id = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_avcodec_find_decoder_by_name",
    ptr,
    name.length(),
  )
  @FfmpegRuntime.wasm_free(ptr)
  if id <= 0 {
    None
  } else {
    Some({ id, name: @utf8.decode_lossy(name), })
  }
}

///|
pub fn Codec::name(self : Codec) -> String {
  self.name
}

///|
pub fn Codec::id(self : Codec) -> Int32 {
  self.id
}

///|
pub struct CodecContext {
  priv mut closed : Bool
  priv codec_id : Int32
}

///|
pub fn CodecContext::new(
  codec : Codec,
) -> CodecContext raise @FfmpegRuntime.FFmpegError {
  if !@FfmpegRuntime.is_wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized(
      "AvCodec::CodecContext::new",
    )
  }
  { closed: false, codec_id: codec.id, }
}

///|
pub fn open_decoder(
  ctx : CodecContext,
  codec : Codec,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  ctx.open(codec)
}

///|
pub fn CodecContext::open(
  self : CodecContext,
  _codec : Codec,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || !@FfmpegRuntime.is_wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized(
      "AvCodec::CodecContext::open",
    )
  }
}

///|
pub fn CodecContext::close(self : CodecContext) -> Unit {
  self.closed = true
}

///|
pub fn CodecContext::is_open(self : CodecContext) -> Bool {
  !self.closed && @FfmpegRuntime.is_wasm_ready()
}

///|
pub fn CodecContext::codec_id(self : CodecContext) -> Int32 {
  if self.closed {
    AV_CODEC_ID_NONE
  } else {
    self.codec_id
  }
}

///|
pub fn CodecContext::set_sample_rate(
  self : CodecContext,
  rate : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let _ = rate
}

///|
pub fn CodecContext::set_channels(
  self : CodecContext,
  channels : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let _ = channels
}

///|
/// Owning packet buffer on JS (supports full in-memory data round-trips).
pub struct Packet {
  priv mut closed : Bool
  priv mut buf : Bytes
  priv mut pts : Int64
  priv mut dts : Int64
  priv mut stream_index : Int32
  priv mut flags : Int32
}

///|
pub fn Packet::new() -> Packet raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(0)
  {
    closed: false,
    buf: Bytes::make(0, b'\x00'),
    pts: -9223372036854775808L,
    dts: -9223372036854775808L,
    stream_index: 0,
    flags: 0,
  }
}

///|
pub fn new_packet() -> Packet raise @FfmpegRuntime.FFmpegError {
  Packet::new()
}

///|
pub fn Packet::close(self : Packet) -> Unit {
  self.unref()
  self.closed = true
}

///|
pub fn Packet::is_closed(self : Packet) -> Bool {
  self.closed
}

///|
pub fn Packet::unref(self : Packet) -> Unit {
  if !self.closed {
    self.buf = Bytes::make(0, b'\x00')
    self.pts = -9223372036854775808L
    self.dts = -9223372036854775808L
    self.stream_index = 0
    self.flags = 0
  }
}

///|
pub fn Packet::data(self : Packet) -> Bytes {
  if self.closed {
    Bytes::make(0, b'\x00')
  } else {
    self.buf
  }
}

///|
pub fn Packet::size(self : Packet) -> Int32 {
  if self.closed {
    0
  } else {
    self.buf.length()
  }
}

///|
pub fn Packet::pts(self : Packet) -> Int64 {
  if self.closed {
    -9223372036854775808L
  } else {
    self.pts
  }
}

///|
pub fn Packet::dts(self : Packet) -> Int64 {
  if self.closed {
    -9223372036854775808L
  } else {
    self.dts
  }
}

///|
pub fn Packet::stream_index(self : Packet) -> Int32 {
  if self.closed {
    0
  } else {
    self.stream_index
  }
}

///|
pub fn Packet::flags(self : Packet) -> Int32 {
  if self.closed {
    0
  } else {
    self.flags
  }
}

///|
pub fn Packet::set_data(
  self : Packet,
  data : Bytes,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.buf = Bytes::from_iter(data.iter())
}

///|
pub fn Packet::with_data(
  data : Bytes,
) -> Packet raise @FfmpegRuntime.FFmpegError {
  let pkt = Packet::new()
  pkt.set_data(data)
  pkt
}

///|
pub fn send_packet(
  _ctx : CodecContext,
  _pkt : Packet?,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  raise @FfmpegRuntime.FFmpegError::not_initialized("AvCodec::send_packet")
}

///|
pub fn CodecContext::send_packet(
  self : CodecContext,
  pkt : Packet?,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  send_packet(self, pkt)
}

///|
pub fn receive_frame_outcome(
  _ctx : CodecContext,
) -> ReceiveOutcome raise @FfmpegRuntime.FFmpegError {
  raise @FfmpegRuntime.FFmpegError::not_initialized(
    "AvCodec::receive_frame_outcome",
  )
}

///|
pub fn CodecContext::receive_frame_outcome(
  self : CodecContext,
) -> ReceiveOutcome raise @FfmpegRuntime.FFmpegError {
  receive_frame_outcome(self)
}

///|
pub fn receive_frame(
  ctx : CodecContext,
) -> @AvUtil.Frame? raise @FfmpegRuntime.FFmpegError {
  match receive_frame_outcome(ctx) {
    Frame(f) => Some(f)
    Eagain | Eof => None
  }
}

///|
pub fn CodecContext::receive_frame(
  self : CodecContext,
) -> @AvUtil.Frame? raise @FfmpegRuntime.FFmpegError {
  receive_frame(self)
}
