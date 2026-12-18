///|
// JS/Wasm backend for opraying/ffmpeg/AvCodec.
//
// Packet / CodecParameters / CodecContext configuration are in-memory.
// C-backed operations delegate to globalThis.__mbt_ffmpeg_wasm when the
// bridge is ready, and raise FFmpegError::not_initialized otherwise.
// pcm_s16le encode/decode is implemented as a pure-JS passthrough so
// the send/receive overlay can be tested without Wasm.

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
  } else if codec_id == AV_CODEC_ID_MPEG4 {
    "mpeg4"
  } else if codec_id == AV_CODEC_ID_RAWVIDEO {
    "rawvideo"
  } else if codec_id == AV_CODEC_ID_H264 {
    "h264"
  } else if codec_id == AV_CODEC_ID_NONE {
    "none"
  } else {
    "unknown"
  }
}

///|
fn codec_id_from_name(name : String) -> Int32 {
  if name == "pcm_s16le" {
    AV_CODEC_ID_PCM_S16LE
  } else if name == "aac" {
    AV_CODEC_ID_AAC
  } else if name == "mpeg4" {
    AV_CODEC_ID_MPEG4
  } else if name == "rawvideo" {
    AV_CODEC_ID_RAWVIDEO
  } else if name == "h264" {
    AV_CODEC_ID_H264
  } else {
    AV_CODEC_ID_NONE
  }
}

///|
fn codec_type_of(id : Int32) -> Int32 {
  if id == AV_CODEC_ID_PCM_S16LE || id == AV_CODEC_ID_AAC {
    AVMEDIA_TYPE_AUDIO
  } else if id == AV_CODEC_ID_MPEG4 ||
    id == AV_CODEC_ID_RAWVIDEO ||
    id == AV_CODEC_ID_H264 {
    AVMEDIA_TYPE_VIDEO
  } else {
    AVMEDIA_TYPE_UNKNOWN
  }
}

///|
fn name_has_nul(name : Bytes) -> Bool {
  for i in 0..<name.length() {
    if name[i] == b'\x00' {
      return true
    }
  }
  false
}

///|
pub fn decoder_exists(name : Bytes) -> Bool {
  find_decoder_by_name(name) is Some(_)
}

///|
pub fn encoder_exists(name : Bytes) -> Bool {
  find_encoder_by_name(name) is Some(_)
}

///|
pub struct Codec {
  priv id : Int32
  priv name : String
}

///|
fn well_known_decoder(codec_id : Int32) -> Codec? {
  if codec_id == AV_CODEC_ID_PCM_S16LE ||
    codec_id == AV_CODEC_ID_AAC ||
    codec_id == AV_CODEC_ID_MPEG4 ||
    codec_id == AV_CODEC_ID_H264 ||
    codec_id == AV_CODEC_ID_RAWVIDEO {
    Some({ id: codec_id, name: codec_name(codec_id), })
  } else {
    None
  }
}

///|
fn well_known_encoder(codec_id : Int32) -> Codec? {
  if codec_id == AV_CODEC_ID_PCM_S16LE ||
    codec_id == AV_CODEC_ID_MPEG4 ||
    codec_id == AV_CODEC_ID_RAWVIDEO {
    Some({ id: codec_id, name: codec_name(codec_id), })
  } else {
    None
  }
}

///|
pub fn find_decoder(codec_id : Int32) -> Codec? {
  if @FfmpegRuntime.is_wasm_ready() {
    let rc = @FfmpegRuntime.wasm_call1(
      "mbt_wasm_avcodec_find_decoder", codec_id,
    )
    if rc == 0 {
      None
    } else {
      Some({ id: codec_id, name: codec_name(codec_id), })
    }
  } else {
    well_known_decoder(codec_id)
  }
}

///|
pub fn find_decoder_by_name(name : Bytes) -> Codec? {
  if name_has_nul(name) {
    return None
  }
  if @FfmpegRuntime.is_wasm_ready() {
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
  } else {
    well_known_decoder(codec_id_from_name(@utf8.decode_lossy(name)))
  }
}

///|
pub fn find_encoder(codec_id : Int32) -> Codec? {
  if @FfmpegRuntime.is_wasm_ready() {
    // No dedicated encoder export on the Wasm bridge yet; well-known
    // software encoders still resolve so the public API is usable.
    well_known_encoder(codec_id)
  } else {
    well_known_encoder(codec_id)
  }
}

///|
pub fn find_encoder_by_name(name : Bytes) -> Codec? {
  if name_has_nul(name) {
    return None
  }
  well_known_encoder(codec_id_from_name(@utf8.decode_lossy(name)))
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
pub fn Codec::codec_type(self : Codec) -> Int32 {
  codec_type_of(self.id)
}

///|
pub struct CodecContext {
  priv mut closed : Bool
  priv mut opened : Bool
  priv mut codec_id : Int32
  priv mut codec_type : Int32
  priv mut width : Int32
  priv mut height : Int32
  priv mut pix_fmt : Int32
  priv mut sample_fmt : Int32
  priv mut sample_rate : Int32
  priv mut channels : Int32
  priv mut channel_layout : UInt64
  priv mut bit_rate : Int64
  priv mut gop_size : Int32
  priv mut max_b_frames : Int32
  priv mut time_base_num : Int64
  priv mut time_base_den : Int64
  priv mut pending_packet : Packet?
  priv mut pending_frame : @AvUtil.Frame?
  priv mut eof_sent : Bool
}

///|
fn empty_context(codec : Codec) -> CodecContext {
  {
    closed: false,
    opened: false,
    codec_id: codec.id,
    codec_type: codec_type_of(codec.id),
    width: 0,
    height: 0,
    pix_fmt: @AvUtil.PIX_FMT_NONE,
    sample_fmt: SAMPLE_FMT_NONE,
    sample_rate: 0,
    channels: 0,
    channel_layout: 0UL,
    bit_rate: 0L,
    gop_size: 0,
    max_b_frames: 0,
    time_base_num: 0L,
    time_base_den: 0L,
    pending_packet: None,
    pending_frame: None,
    eof_sent: false,
  }
}

///|
fn require_writable(
  self : CodecContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || self.opened {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
}

///|
fn require_open(self : CodecContext) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || !self.opened {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
}

///|
pub fn CodecContext::new(
  codec : Codec,
) -> CodecContext raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(0)
  empty_context(codec)
}

///|
pub fn CodecContext::open_with_options(
  self : CodecContext,
  codec : Codec,
  _options : @AvUtil.Dictionary?,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || self.opened {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.codec_id = codec.id
  self.codec_type = codec_type_of(codec.id)
  self.opened = true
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
  codec : Codec,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.open_with_options(codec, None)
}

///|
pub fn CodecContext::close(self : CodecContext) -> Unit {
  self.closed = true
  self.opened = false
  self.pending_packet = None
  self.pending_frame = None
}

///|
pub fn CodecContext::is_open(self : CodecContext) -> Bool {
  !self.closed && self.opened
}

///|
pub fn CodecContext::is_closed(self : CodecContext) -> Bool {
  self.closed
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
pub fn CodecContext::codec_type(self : CodecContext) -> Int32 {
  if self.closed {
    AVMEDIA_TYPE_UNKNOWN
  } else {
    self.codec_type
  }
}

///|
pub fn CodecContext::set_sample_rate(
  self : CodecContext,
  rate : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  if rate <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.sample_rate = rate
}

///|
pub fn CodecContext::set_channels(
  self : CodecContext,
  channels : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  if channels <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.channels = channels
  if channels == 1 {
    self.channel_layout = CHANNEL_LAYOUT_MONO
  } else if channels == 2 {
    self.channel_layout = CHANNEL_LAYOUT_STEREO
  }
}

///|
pub fn CodecContext::set_channel_layout(
  self : CodecContext,
  mask : UInt64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  if mask == 0UL {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.channel_layout = mask
  if mask == CHANNEL_LAYOUT_MONO {
    self.channels = 1
  } else if mask == CHANNEL_LAYOUT_STEREO {
    self.channels = 2
  }
}

///|
pub fn CodecContext::set_width(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  if v <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.width = v
}

///|
pub fn CodecContext::set_height(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  if v <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.height = v
}

///|
pub fn CodecContext::set_pix_fmt(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  self.pix_fmt = v
}

///|
pub fn CodecContext::set_sample_fmt(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  self.sample_fmt = v
}

///|
pub fn CodecContext::set_bit_rate(
  self : CodecContext,
  v : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  if v < 0L {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.bit_rate = v
}

///|
pub fn CodecContext::set_gop_size(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  if v < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.gop_size = v
}

///|
pub fn CodecContext::set_max_b_frames(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  if v < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.max_b_frames = v
}

///|
pub fn CodecContext::set_time_base(
  self : CodecContext,
  tb : @AvUtil.Rational,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  if tb.den == 0L {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.time_base_num = tb.num
  self.time_base_den = tb.den
}

///|
pub fn CodecContext::sample_rate(self : CodecContext) -> Int32 {
  if self.closed {
    0
  } else {
    self.sample_rate
  }
}

///|
pub fn CodecContext::channels(self : CodecContext) -> Int32 {
  if self.closed {
    0
  } else {
    self.channels
  }
}

///|
pub fn CodecContext::channel_layout(self : CodecContext) -> UInt64 {
  if self.closed {
    0UL
  } else {
    self.channel_layout
  }
}

///|
pub fn CodecContext::width(self : CodecContext) -> Int32 {
  if self.closed {
    0
  } else {
    self.width
  }
}

///|
pub fn CodecContext::height(self : CodecContext) -> Int32 {
  if self.closed {
    0
  } else {
    self.height
  }
}

///|
pub fn CodecContext::pix_fmt(self : CodecContext) -> Int32 {
  if self.closed {
    @AvUtil.PIX_FMT_NONE
  } else {
    self.pix_fmt
  }
}

///|
pub fn CodecContext::sample_fmt(self : CodecContext) -> Int32 {
  if self.closed {
    SAMPLE_FMT_NONE
  } else {
    self.sample_fmt
  }
}

///|
pub fn CodecContext::bit_rate(self : CodecContext) -> Int64 {
  if self.closed {
    0L
  } else {
    self.bit_rate
  }
}

///|
pub fn CodecContext::gop_size(self : CodecContext) -> Int32 {
  if self.closed {
    0
  } else {
    self.gop_size
  }
}

///|
pub fn CodecContext::max_b_frames(self : CodecContext) -> Int32 {
  if self.closed {
    0
  } else {
    self.max_b_frames
  }
}

///|
pub fn CodecContext::time_base(self : CodecContext) -> @AvUtil.Rational {
  if self.closed {
    @AvUtil.Rational::new(0L, 0L)
  } else {
    @AvUtil.Rational::new(self.time_base_num, self.time_base_den)
  }
}

///|
pub fn CodecContext::flush_buffers(
  self : CodecContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_open(self)
  self.pending_packet = None
  self.pending_frame = None
  self.eof_sent = false
}

///|
/// Owning packet buffer on JS (supports full in-memory data round-trips).
pub struct Packet {
  priv mut closed : Bool
  priv mut buf : Bytes
  priv mut pts : Int64
  priv mut dts : Int64
  priv mut duration : Int64
  priv mut stream_index : Int32
  priv mut flags : Int32
}

///|
pub fn Packet::new() -> Packet raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(0)
  {
    closed: false,
    buf: Bytes::make(0, b'\x00'),
    pts: AV_NOPTS_VALUE,
    dts: AV_NOPTS_VALUE,
    duration: 0L,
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
    self.pts = AV_NOPTS_VALUE
    self.dts = AV_NOPTS_VALUE
    self.duration = 0L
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
    AV_NOPTS_VALUE
  } else {
    self.pts
  }
}

///|
pub fn Packet::dts(self : Packet) -> Int64 {
  if self.closed {
    AV_NOPTS_VALUE
  } else {
    self.dts
  }
}

///|
pub fn Packet::duration(self : Packet) -> Int64 {
  if self.closed {
    0L
  } else {
    self.duration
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
fn require_packet_open(self : Packet) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
}

///|
pub fn Packet::set_pts(
  self : Packet,
  v : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
  self.pts = v
}

///|
pub fn Packet::set_dts(
  self : Packet,
  v : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
  self.dts = v
}

///|
pub fn Packet::set_duration(
  self : Packet,
  v : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
  self.duration = v
}

///|
pub fn Packet::set_stream_index(
  self : Packet,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
  self.stream_index = v
}

///|
pub fn Packet::set_flags(
  self : Packet,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
  self.flags = v
}

///|
pub fn Packet::rescale_ts(
  self : Packet,
  src_tb : @AvUtil.Rational,
  dst_tb : @AvUtil.Rational,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
  if !src_tb.is_valid() || !dst_tb.is_valid() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.pts != AV_NOPTS_VALUE {
    self.pts = src_tb.rescale(self.pts, dst_tb)
  }
  if self.dts != AV_NOPTS_VALUE {
    self.dts = src_tb.rescale(self.dts, dst_tb)
  }
  self.duration = src_tb.rescale(self.duration, dst_tb)
}

///|
pub fn Packet::set_data(
  self : Packet,
  data : Bytes,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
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
fn is_pcm(id : Int32) -> Bool {
  id == AV_CODEC_ID_PCM_S16LE
}

///|
fn pcm_bytes_per_sample(channels : Int32) -> Int32 {
  let ch = if channels > 0 { channels } else { 1 }
  ch * 2
}

///|
pub fn send_packet(
  ctx : CodecContext,
  pkt : Packet?,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  ctx.send_packet(pkt)
}

///|
pub fn CodecContext::send_packet(
  self : CodecContext,
  pkt : Packet?,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_open(self)
  if !is_pcm(self.codec_id) {
    raise @FfmpegRuntime.FFmpegError::not_initialized("AvCodec::send_packet")
  }
  if self.pending_frame is Some(_) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_eagain())
  }
  match pkt {
    None => self.eof_sent = true
    Some(p) => {
      if p.is_closed() {
        @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
      }
      let bps = pcm_bytes_per_sample(self.channels)
      let n = if bps > 0 { p.size() / bps } else { 0 }
      let frame = @AvUtil.Frame::new()
      frame.set_format(SAMPLE_FMT_S16)
      frame.set_sample_rate(self.sample_rate)
      frame.set_nb_samples(n)
      frame.get_buffer(0)
      frame.copy_plane_from(0, p.data())
      self.pending_frame = Some(frame)
    }
  }
}

///|
pub fn receive_frame_outcome(
  ctx : CodecContext,
) -> ReceiveOutcome raise @FfmpegRuntime.FFmpegError {
  ctx.receive_frame_outcome()
}

///|
pub fn CodecContext::receive_frame_outcome(
  self : CodecContext,
) -> ReceiveOutcome raise @FfmpegRuntime.FFmpegError {
  require_open(self)
  if !is_pcm(self.codec_id) {
    raise @FfmpegRuntime.FFmpegError::not_initialized(
      "AvCodec::receive_frame_outcome",
    )
  }
  match self.pending_frame {
    Some(frame) => {
      self.pending_frame = None
      ReceiveOutcome::Frame(frame)
    }
    None =>
      if self.eof_sent {
        ReceiveOutcome::Eof
      } else {
        ReceiveOutcome::Eagain
      }
  }
}

///|
pub fn receive_frame(
  ctx : CodecContext,
) -> @AvUtil.Frame? raise @FfmpegRuntime.FFmpegError {
  match receive_frame_outcome(ctx) {
    ReceiveOutcome::Frame(f) => Some(f)
    ReceiveOutcome::Eagain => None
    ReceiveOutcome::Eof => {
      let code = @FfmpegRuntime.averror_eof()
      raise @FfmpegRuntime.FFmpegError(
        code~,
        message=@FfmpegRuntime.error_message(code),
      )
    }
  }
}

///|
pub fn CodecContext::receive_frame(
  self : CodecContext,
) -> @AvUtil.Frame? raise @FfmpegRuntime.FFmpegError {
  receive_frame(self)
}

///|
pub fn send_frame(
  ctx : CodecContext,
  frame : @AvUtil.Frame?,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  ctx.send_frame(frame)
}

///|
pub fn CodecContext::send_frame(
  self : CodecContext,
  frame : @AvUtil.Frame?,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_open(self)
  if !is_pcm(self.codec_id) {
    raise @FfmpegRuntime.FFmpegError::not_initialized("AvCodec::send_frame")
  }
  if self.pending_packet is Some(_) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_eagain())
  }
  match frame {
    None => self.eof_sent = true
    Some(f) => {
      if f.is_closed() {
        @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
      }
      let n = f.nb_samples() * pcm_bytes_per_sample(self.channels)
      let payload = match f.plane_bytes(0, n) {
        Some(b) => b
        None => Bytes::make(0, b'\x00')
      }
      let pkt = Packet::with_data(payload)
      pkt.set_duration(f.nb_samples().to_int64())
      self.pending_packet = Some(pkt)
    }
  }
}

///|
pub fn receive_packet_outcome(
  ctx : CodecContext,
) -> ReceivePacketOutcome raise @FfmpegRuntime.FFmpegError {
  ctx.receive_packet_outcome()
}

///|
pub fn CodecContext::receive_packet_outcome(
  self : CodecContext,
) -> ReceivePacketOutcome raise @FfmpegRuntime.FFmpegError {
  require_open(self)
  if !is_pcm(self.codec_id) {
    raise @FfmpegRuntime.FFmpegError::not_initialized(
      "AvCodec::receive_packet_outcome",
    )
  }
  match self.pending_packet {
    Some(pkt) => {
      self.pending_packet = None
      ReceivePacketOutcome::Packet(pkt)
    }
    None =>
      if self.eof_sent {
        ReceivePacketOutcome::Eof
      } else {
        ReceivePacketOutcome::Eagain
      }
  }
}

///|
pub fn receive_packet(
  ctx : CodecContext,
) -> ReceivePacketOutcome raise @FfmpegRuntime.FFmpegError {
  receive_packet_outcome(ctx)
}

///|
pub fn CodecContext::receive_packet(
  self : CodecContext,
) -> ReceivePacketOutcome raise @FfmpegRuntime.FFmpegError {
  receive_packet(self)
}

///|
pub fn CodecContext::prepare_frame(
  self : CodecContext,
  frame : @AvUtil.Frame,
  nb_samples : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.codec_type == AVMEDIA_TYPE_AUDIO || self.sample_rate > 0 {
    if nb_samples <= 0 && frame.nb_samples() <= 0 {
      @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
    }
    frame.set_format(self.sample_fmt)
    frame.set_sample_rate(self.sample_rate)
    if nb_samples > 0 {
      frame.set_nb_samples(nb_samples)
    }
    frame.get_buffer(0)
  } else {
    if self.width <= 0 || self.height <= 0 {
      @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
    }
    frame.set_width(self.width)
    frame.set_height(self.height)
    frame.set_format(self.pix_fmt)
    frame.get_buffer(0)
  }
}

///|
pub fn CodecContext::new_frame(
  self : CodecContext,
  nb_samples : Int32,
) -> @AvUtil.Frame raise @FfmpegRuntime.FFmpegError {
  let frame = @AvUtil.Frame::new()
  self.prepare_frame(frame, nb_samples)
  frame
}

///|
pub fn set_frame_pts(
  frame : @AvUtil.Frame,
  _pts : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if frame.is_closed() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
}

///|
pub fn frame_pts(_frame : @AvUtil.Frame) -> Int64 {
  AV_NOPTS_VALUE
}

///|
pub struct CodecParameters {
  priv mut closed : Bool
  priv mut codec_type : Int32
  priv mut codec_id : Int32
  priv mut width : Int32
  priv mut height : Int32
  priv mut format : Int32
  priv mut sample_rate : Int32
  priv mut channels : Int32
  priv mut bit_rate : Int64
  priv mut extradata : Bytes
}

///|
pub fn CodecParameters::new() -> CodecParameters raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(0)
  {
    closed: false,
    codec_type: AVMEDIA_TYPE_UNKNOWN,
    codec_id: AV_CODEC_ID_NONE,
    width: 0,
    height: 0,
    format: -1,
    sample_rate: 0,
    channels: 0,
    bit_rate: 0L,
    extradata: Bytes::make(0, b'\x00'),
  }
}

///|
pub fn CodecParameters::close(self : CodecParameters) -> Unit {
  self.closed = true
  self.codec_type = AVMEDIA_TYPE_UNKNOWN
  self.codec_id = AV_CODEC_ID_NONE
  self.width = 0
  self.height = 0
  self.format = -1
  self.sample_rate = 0
  self.channels = 0
  self.bit_rate = 0L
  self.extradata = Bytes::make(0, b'\x00')
}

///|
pub fn CodecParameters::is_closed(self : CodecParameters) -> Bool {
  self.closed
}

///|
pub fn CodecParameters::codec_type(self : CodecParameters) -> Int32 {
  self.codec_type
}

///|
pub fn CodecParameters::codec_id(self : CodecParameters) -> Int32 {
  self.codec_id
}

///|
pub fn CodecParameters::width(self : CodecParameters) -> Int32 {
  self.width
}

///|
pub fn CodecParameters::height(self : CodecParameters) -> Int32 {
  self.height
}

///|
pub fn CodecParameters::format(self : CodecParameters) -> Int32 {
  self.format
}

///|
pub fn CodecParameters::sample_rate(self : CodecParameters) -> Int32 {
  self.sample_rate
}

///|
pub fn CodecParameters::channels(self : CodecParameters) -> Int32 {
  self.channels
}

///|
pub fn CodecParameters::bit_rate(self : CodecParameters) -> Int64 {
  self.bit_rate
}

///|
pub fn CodecParameters::extradata(self : CodecParameters) -> Bytes {
  self.extradata
}

///|
pub fn CodecContext::from_parameters(
  self : CodecContext,
  params : CodecParameters,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  if params.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.codec_type = params.codec_type
  self.codec_id = params.codec_id
  self.width = params.width
  self.height = params.height
  self.pix_fmt = params.format
  self.sample_fmt = params.format
  self.sample_rate = params.sample_rate
  self.channels = params.channels
  self.bit_rate = params.bit_rate
}

///|
pub fn parameters_from_context(
  ctx : CodecContext,
) -> CodecParameters raise @FfmpegRuntime.FFmpegError {
  if ctx.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let par = CodecParameters::new()
  par.codec_type = ctx.codec_type
  par.codec_id = ctx.codec_id
  par.width = ctx.width
  par.height = ctx.height
  par.format = if ctx.codec_type == AVMEDIA_TYPE_AUDIO {
    ctx.sample_fmt
  } else {
    ctx.pix_fmt
  }
  par.sample_rate = ctx.sample_rate
  par.channels = ctx.channels
  par.bit_rate = ctx.bit_rate
  par
}
