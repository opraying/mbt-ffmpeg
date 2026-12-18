///|
// JS/Wasm backend for opraying/ffmpeg/AvCodec.
//
// When `globalThis.__mbt_ffmpeg_wasm.ready` is true, codec operations
// dispatch through the `mbt_wasm_*` handle-table C-ABI (positive int32
// slots on CodecContext; temporary packet/frame slots are closed before
// return). When the bridge is not ready, Packet / CodecParameters /
// CodecContext configuration stay in-memory and pcm_s16le encode/decode
// is a pure-JS passthrough; other C-backed codecs raise NotInitialized.

///|
extern "js" fn js_wasm_call3(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   return b.call(name, a0 | 0, a1 | 0, a2 | 0) | 0;
  #| }

///|
extern "js" fn js_wasm_call7(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  a4 : Int32,
  a5 : Int32,
  a6 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2, a3, a4, a5, a6) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   return b.call(name, a0 | 0, a1 | 0, a2 | 0, a3 | 0, a4 | 0, a5 | 0, a6 | 0) | 0;
  #| }

///|
extern "js" fn js_wasm_call_string1(name : String, a0 : Int32) -> String =
  #| (name, a0) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.callString !== "function") return "";
  #|   return String(b.callString(name, a0 | 0));
  #| }

///|
extern "js" fn js_i64_lo(v : Int64) -> Int32 =
  #| (v) => Number(BigInt(v) & 0xffffffffn) | 0

///|
extern "js" fn js_i64_hi(v : Int64) -> Int32 =
  #| (v) => Number((BigInt(v) >> 32n) & 0xffffffffn) | 0

///|
extern "js" fn js_i64_join(lo : Int32, hi : Int32) -> Int64 =
  #| (lo, hi) => BigInt.asIntN(64, (BigInt(hi | 0) << 32n) | BigInt((lo | 0) >>> 0))

///|
extern "js" fn js_u64_lo(v : UInt64) -> Int32 =
  #| (v) => Number(BigInt(v) & 0xffffffffn) | 0

///|
extern "js" fn js_u64_hi(v : UInt64) -> Int32 =
  #| (v) => Number((BigInt(v) >> 32n) & 0xffffffffn) | 0

///|
fn wasm_ready() -> Bool {
  @FfmpegRuntime.is_wasm_ready()
}

///|
fn wasm_live_handle(handle : Int32) -> Bool {
  handle > 0 && wasm_ready()
}

///|
fn wasm_check_handle(rc : Int32) -> Int32 raise @FfmpegRuntime.FFmpegError {
  if rc <= 0 {
    let code = if rc < 0 { rc } else { @FfmpegRuntime.averror_enomem() }
    @FfmpegRuntime.check(code)
  }
  rc
}

///|
fn wasm_last_i64() -> Int64 {
  js_i64_join(
    @FfmpegRuntime.wasm_call0("mbt_wasm_last_i64_lo"),
    @FfmpegRuntime.wasm_call0("mbt_wasm_last_i64_hi"),
  )
}

///|
fn wasm_close_slot(c_name : String, handle : Int32) -> Unit {
  if handle > 0 {
    ignore(@FfmpegRuntime.wasm_call1(c_name, handle))
  }
}

///|
fn avcodec_version() -> UInt32 {
  if wasm_ready() {
    @FfmpegRuntime.wasm_call0("mbt_wasm_avcodec_version").reinterpret_as_uint()
  } else {
    0U
  }
}

///|
pub fn codec_name(codec_id : Int32) -> String {
  if wasm_ready() {
    let s = js_wasm_call_string1("mbt_wasm_avcodec_name", codec_id)
    if !s.is_empty() {
      return s
    }
  }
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
  priv encoder : Bool
}

///|
fn well_known_decoder(codec_id : Int32) -> Codec? {
  if codec_id == AV_CODEC_ID_PCM_S16LE ||
    codec_id == AV_CODEC_ID_AAC ||
    codec_id == AV_CODEC_ID_MPEG4 ||
    codec_id == AV_CODEC_ID_H264 ||
    codec_id == AV_CODEC_ID_RAWVIDEO {
    Some({ id: codec_id, name: codec_name(codec_id), encoder: false, })
  } else {
    None
  }
}

///|
fn well_known_encoder(codec_id : Int32) -> Codec? {
  if codec_id == AV_CODEC_ID_PCM_S16LE ||
    codec_id == AV_CODEC_ID_MPEG4 ||
    codec_id == AV_CODEC_ID_RAWVIDEO {
    Some({ id: codec_id, name: codec_name(codec_id), encoder: true, })
  } else {
    None
  }
}

///|
fn find_codec_by_name(name : Bytes, encoder~ : Bool) -> Codec? {
  if name_has_nul(name) {
    return None
  }
  if wasm_ready() {
    let ptr = @FfmpegRuntime.wasm_alloc_bytes(name)
    if ptr == 0 {
      return None
    }
    let c_name = if encoder {
      "mbt_wasm_avcodec_find_encoder_by_name"
    } else {
      "mbt_wasm_avcodec_find_decoder_by_name"
    }
    let id = @FfmpegRuntime.wasm_call2(c_name, ptr, name.length())
    @FfmpegRuntime.wasm_free(ptr)
    if id <= 0 {
      None
    } else {
      Some({ id, name: @utf8.decode_lossy(name), encoder, })
    }
  } else {
    let id = codec_id_from_name(@utf8.decode_lossy(name))
    if encoder {
      well_known_encoder(id)
    } else {
      well_known_decoder(id)
    }
  }
}

///|
pub fn find_decoder(codec_id : Int32) -> Codec? {
  if wasm_ready() {
    let rc = @FfmpegRuntime.wasm_call1(
      "mbt_wasm_avcodec_find_decoder", codec_id,
    )
    if rc == 0 {
      None
    } else {
      Some({ id: codec_id, name: codec_name(codec_id), encoder: false, })
    }
  } else {
    well_known_decoder(codec_id)
  }
}

///|
pub fn find_decoder_by_name(name : Bytes) -> Codec? {
  find_codec_by_name(name, encoder=false)
}

///|
pub fn find_encoder(codec_id : Int32) -> Codec? {
  if wasm_ready() {
    let rc = @FfmpegRuntime.wasm_call1(
      "mbt_wasm_avcodec_find_encoder", codec_id,
    )
    if rc == 0 {
      None
    } else {
      Some({ id: codec_id, name: codec_name(codec_id), encoder: true, })
    }
  } else {
    well_known_encoder(codec_id)
  }
}

///|
pub fn find_encoder_by_name(name : Bytes) -> Codec? {
  find_codec_by_name(name, encoder=true)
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
  priv mut handle : Int32
  priv mut scratch_pkt : Int32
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
  priv mut thread_count : Int32
  priv mut thread_type : Int32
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
    handle: 0,
    scratch_pkt: 0,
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
    thread_count: 0,
    thread_type: 0,
    time_base_num: 0L,
    time_base_den: 0L,
    pending_packet: None,
    pending_frame: None,
    eof_sent: false,
  }
}

///|
fn wasm_sync(
  target : CodecContext,
  c_name : String,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if wasm_live_handle(target.handle) {
    @FfmpegRuntime.check(@FfmpegRuntime.wasm_call2(c_name, target.handle, v))
  }
}

///|
fn require_writable(
  target : CodecContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if target.closed || target.opened {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
}

///|
fn require_open(target : CodecContext) -> Unit raise @FfmpegRuntime.FFmpegError {
  if target.closed || !target.opened {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
}

///|
pub fn CodecContext::new(
  codec : Codec,
) -> CodecContext raise @FfmpegRuntime.FFmpegError {
  let ctx = empty_context(codec)
  if wasm_ready() {
    let encoder = if codec.encoder { 1 } else { 0 }
    let h = @FfmpegRuntime.wasm_call2(
      "mbt_wasm_avcodec_alloc_context",
      codec.id,
      encoder,
    )
    ctx.handle = wasm_check_handle(h)
  }
  ctx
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
  if wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(
      @FfmpegRuntime.wasm_call1("mbt_wasm_avcodec_open", self.handle),
    )
  }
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
  if wasm_live_handle(self.scratch_pkt) {
    wasm_close_slot("mbt_wasm_packet_close", self.scratch_pkt)
  }
  self.scratch_pkt = 0
  if wasm_live_handle(self.handle) {
    wasm_close_slot("mbt_wasm_avcodec_close", self.handle)
  }
  self.handle = 0
  self.closed = true
  self.opened = false
  self.pending_packet = None
  self.pending_frame = None
}

///|
pub fn CodecContext::is_open(self : CodecContext) -> Bool {
  if self.closed {
    return false
  }
  if wasm_live_handle(self.handle) {
    return @FfmpegRuntime.wasm_call1("mbt_wasm_avcodec_is_open", self.handle) !=
      0
  }
  self.opened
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
  wasm_sync(self, "mbt_wasm_avcodec_set_sample_rate", rate)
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
  wasm_sync(self, "mbt_wasm_avcodec_set_channels", channels)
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
  if wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(
      js_wasm_call3(
        "mbt_wasm_avcodec_set_channel_layout",
        self.handle,
        js_u64_lo(mask),
        js_u64_hi(mask),
      ),
    )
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
  wasm_sync(self, "mbt_wasm_avcodec_set_width", v)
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
  wasm_sync(self, "mbt_wasm_avcodec_set_height", v)
  self.height = v
}

///|
pub fn CodecContext::set_pix_fmt(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  wasm_sync(self, "mbt_wasm_avcodec_set_pix_fmt", v)
  self.pix_fmt = v
}

///|
pub fn CodecContext::set_sample_fmt(
  self : CodecContext,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  wasm_sync(self, "mbt_wasm_avcodec_set_sample_fmt", v)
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
  if wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(
      js_wasm_call3(
        "mbt_wasm_avcodec_set_bit_rate",
        self.handle,
        js_i64_lo(v),
        js_i64_hi(v),
      ),
    )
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
  wasm_sync(self, "mbt_wasm_avcodec_set_gop_size", v)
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
  wasm_sync(self, "mbt_wasm_avcodec_set_max_b_frames", v)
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
  if wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(
      js_wasm_call3(
        "mbt_wasm_avcodec_set_time_base",
        self.handle,
        tb.num.to_int(),
        tb.den.to_int(),
      ),
    )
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
  if wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(
      @FfmpegRuntime.wasm_call1("mbt_wasm_avcodec_flush_buffers", self.handle),
    )
  }
  self.pending_packet = None
  self.pending_frame = None
  self.eof_sent = false
}

///|
/// Owning packet buffer on JS (supports full in-memory data round-trips).
extern "js" fn js_packet_bytes_clone(b : Bytes) -> Bytes =
  #| (b) => b.slice()

///|
extern "js" fn js_pkt_call1_opt(name : String, a0 : Int32) -> Int32 =
  #| (name, a0) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return -1;
  #|   try {
  #|     if (typeof b.call1 === "function") return b.call1(name, a0 | 0) | 0;
  #|     if (typeof b.call === "function") return b.call(name, a0 | 0) | 0;
  #|   } catch (_) {}
  #|   return -1;
  #| }

///|
pub struct Packet {
  priv mut closed : Bool
  priv mut buf : Bytes
  priv mut pts : Int64
  priv mut dts : Int64
  priv mut duration : Int64
  priv mut stream_index : Int32
  priv mut flags : Int32
  priv mut wasm_handle : Int32
  priv mut wasm_gen : Int
  priv mut wasm_dirty : Bool
  priv mut side_data : Array[(Int32, Bytes)]
  priv mut wasm_size : Int32
  priv mut js_data_dirty : Bool
  priv mut js_meta_dirty : Bool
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
    wasm_handle: 0,
    wasm_gen: 0,
    wasm_dirty: false,
    side_data: [],
    wasm_size: 0,
    js_data_dirty: false,
    js_meta_dirty: false,
  }
}

///|
fn Packet::has_live_wasm(self : Packet) -> Bool {
  if self.wasm_handle <= 0 {
    return false
  }
  let gen = @FfmpegRuntime.wasm_generation()
  if gen == 0 || gen != self.wasm_gen {
    self.wasm_handle = 0
    self.wasm_gen = 0
    self.wasm_dirty = false
    self.wasm_size = 0
    self.js_data_dirty = false
    self.js_meta_dirty = false
    return false
  }
  true
}

///|
fn Packet::release_wasm(self : Packet) -> Unit {
  if self.has_live_wasm() {
    wasm_close_slot("mbt_wasm_packet_close", self.wasm_handle)
  }
  self.wasm_handle = 0
  self.wasm_gen = 0
  self.wasm_dirty = false
  self.wasm_size = 0
  self.js_data_dirty = false
  self.js_meta_dirty = false
}

///|
fn Packet::wasm_materialize(self : Packet) -> Unit {
  if !self.wasm_dirty || !self.has_live_wasm() {
    return
  }
  let h = self.wasm_handle
  let n = @FfmpegRuntime.wasm_call1("mbt_wasm_packet_copy_data", h)
  if n > 0 {
    let ptr = @FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_ptr")
    let len = @FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_len")
    self.buf = @FfmpegRuntime.wasm_read_bytes(ptr, len)
    ignore(@FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_free"))
  } else {
    self.buf = Bytes::make(0, b'\x00')
  }
  self.wasm_size = self.buf.length()
  self.wasm_dirty = false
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
    self.release_wasm()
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
    if self.wasm_dirty {
      self.wasm_materialize()
    }
    self.buf
  }
}

///|
pub fn Packet::size(self : Packet) -> Int32 {
  if self.closed {
    0
  } else if self.wasm_dirty && self.has_live_wasm() {
    if self.wasm_size >= 0 {
      self.wasm_size
    } else {
      self.wasm_materialize()
      self.buf.length()
    }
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
fn require_packet_open(
  target : Packet,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if target.closed {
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
  if self.has_live_wasm() {
    self.js_meta_dirty = true
  }
}

///|
pub fn Packet::set_dts(
  self : Packet,
  v : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
  self.dts = v
  if self.has_live_wasm() {
    self.js_meta_dirty = true
  }
}

///|
pub fn Packet::set_duration(
  self : Packet,
  v : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
  self.duration = v
  if self.has_live_wasm() {
    self.js_meta_dirty = true
  }
}

///|
pub fn Packet::set_stream_index(
  self : Packet,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
  self.stream_index = v
  if self.has_live_wasm() {
    self.js_meta_dirty = true
  }
}

///|
pub fn Packet::set_flags(
  self : Packet,
  v : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
  self.flags = v
  if self.has_live_wasm() {
    self.js_meta_dirty = true
  }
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
  if self.has_live_wasm() {
    self.js_meta_dirty = true
  }
}

///|
pub fn Packet::set_data(
  self : Packet,
  data : Bytes,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
  self.buf = js_packet_bytes_clone(data)
  self.wasm_dirty = false
  self.wasm_size = self.buf.length()
  if self.has_live_wasm() {
    self.js_data_dirty = true
  }
}

///|
fn wasm_sync_packet_meta(h : Int32, pkt : Packet) -> Unit {
  ignore(
    @FfmpegRuntime.wasm_call2(
      "mbt_wasm_packet_set_stream_index",
      h,
      pkt.stream_index,
    ),
  )
  ignore(@FfmpegRuntime.wasm_call2("mbt_wasm_packet_set_flags", h, pkt.flags))
  ignore(
    @FfmpegRuntime.wasm_call3(
      "mbt_wasm_packet_set_pts",
      h,
      js_i64_lo(pkt.pts),
      js_i64_hi(pkt.pts),
    ),
  )
  ignore(
    @FfmpegRuntime.wasm_call3(
      "mbt_wasm_packet_set_dts",
      h,
      js_i64_lo(pkt.dts),
      js_i64_hi(pkt.dts),
    ),
  )
}

///|
/// Adopt a Wasm AVPacket handle into a fresh JS Packet with metadata synced
/// and payload kept lazily in Wasm (zero payload download until data() is called).
pub fn Packet::wasm_adopt(
  handle : Int32,
) -> Packet raise @FfmpegRuntime.FFmpegError {
  let pkt = Packet::new()
  let sz = js_pkt_call1_opt("mbt_wasm_packet_size", handle)
  pkt.stream_index = @FfmpegRuntime.wasm_call1(
    "mbt_wasm_packet_stream_index",
    handle,
  )
  pkt.flags = @FfmpegRuntime.wasm_call1("mbt_wasm_packet_flags", handle)
  ignore(@FfmpegRuntime.wasm_call1("mbt_wasm_packet_pts", handle))
  pkt.pts = wasm_last_i64()
  ignore(@FfmpegRuntime.wasm_call1("mbt_wasm_packet_dts", handle))
  pkt.dts = wasm_last_i64()
  pkt.wasm_handle = handle
  pkt.wasm_gen = @FfmpegRuntime.wasm_generation()
  pkt.wasm_dirty = true
  pkt.wasm_size = if sz >= 0 { sz } else { -1 }
  pkt.js_data_dirty = false
  pkt.js_meta_dirty = false
  pkt
}

///|
/// Borrow a live Wasm AVPacket handle for self without closing it on return.
/// If self already has a resident handle, syncs only dirty metadata/data (zero
/// payload upload when untouched or only metadata changed). Otherwise uploads
/// once and attaches the handle to self (released on close()/unref()).
pub fn Packet::wasm_borrow_handle(
  self : Packet,
) -> (Int32, Bool) raise @FfmpegRuntime.FFmpegError {
  require_packet_open(self)
  if self.has_live_wasm() {
    let h = self.wasm_handle
    if self.js_data_dirty {
      let data = self.buf
      let ptr = if data.length() == 0 {
        0
      } else {
        @FfmpegRuntime.wasm_scratch_write(data)
      }
      if data.length() > 0 && ptr == 0 {
        @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
      }
      let rc = @FfmpegRuntime.wasm_call3(
        "mbt_wasm_packet_set_data",
        h,
        ptr,
        data.length(),
      )
      @FfmpegRuntime.wasm_scratch_release(ptr)
      if rc < 0 {
        @FfmpegRuntime.check(rc)
      }
      self.js_data_dirty = false
      self.js_meta_dirty = true
    }
    if self.js_meta_dirty {
      wasm_sync_packet_meta(h, self)
      self.js_meta_dirty = false
    }
    return (h, false)
  }
  let h = wasm_check_handle(@FfmpegRuntime.wasm_call0("mbt_wasm_packet_new"))
  errdefer wasm_close_slot("mbt_wasm_packet_close", h)
  wasm_fill_packet(h, self)
  (h, true)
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
fn wasm_fill_packet(h : Int32, pkt : Packet) -> Unit raise @FfmpegRuntime.FFmpegError {
  let data = pkt.data()
  let ptr = if data.length() == 0 {
    0
  } else {
    @FfmpegRuntime.wasm_scratch_write(data)
  }
  if data.length() > 0 && ptr == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  let rc = @FfmpegRuntime.wasm_call3("mbt_wasm_packet_set_data", h, ptr, data.length())
  @FfmpegRuntime.wasm_scratch_release(ptr)
  if rc < 0 {
    @FfmpegRuntime.check(rc)
  }
  ignore(
    @FfmpegRuntime.wasm_call2(
      "mbt_wasm_packet_set_stream_index",
      h,
      pkt.stream_index(),
    ),
  )
  ignore(@FfmpegRuntime.wasm_call2("mbt_wasm_packet_set_flags", h, pkt.flags()))
  ignore(
    @FfmpegRuntime.wasm_call3(
      "mbt_wasm_packet_set_pts",
      h,
      js_i64_lo(pkt.pts()),
      js_i64_hi(pkt.pts()),
    ),
  )
  ignore(
    @FfmpegRuntime.wasm_call3(
      "mbt_wasm_packet_set_dts",
      h,
      js_i64_lo(pkt.dts()),
      js_i64_hi(pkt.dts()),
    ),
  )
}

///|
fn wasm_map_receive(rc : Int32) -> Int32 raise @FfmpegRuntime.FFmpegError {
  if rc >= 0 {
    1
  } else if rc == @FfmpegRuntime.averror_eagain() {
    0
  } else if rc == @FfmpegRuntime.averror_eof() {
    -1
  } else {
    @FfmpegRuntime.check(rc)
    0
  }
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
  if wasm_live_handle(self.handle) {
    match pkt {
      None =>
        @FfmpegRuntime.check(
          @FfmpegRuntime.wasm_call2(
            "mbt_wasm_avcodec_send_packet",
            self.handle,
            0,
          ),
        )
      Some(p) => {
        let (ph, ph_temp) = p.wasm_borrow_handle()
        let rc = @FfmpegRuntime.wasm_call2(
          "mbt_wasm_avcodec_send_packet",
          self.handle,
          ph,
        )
        if ph_temp {
          wasm_close_slot("mbt_wasm_packet_close", ph)
        }
        @FfmpegRuntime.check(rc)
      }
    }
    return
  }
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
  if wasm_live_handle(self.handle) {
    let rc = @FfmpegRuntime.wasm_call1(
      "mbt_wasm_avcodec_receive_frame",
      self.handle,
    )
    match wasm_map_receive(rc) {
      1 => {
        let fh = @FfmpegRuntime.wasm_call0("mbt_wasm_last_handle")
        ReceiveOutcome::Frame(@AvUtil.wasm_adopt_frame(fh))
      }
      -1 => ReceiveOutcome::Eof
      _ => ReceiveOutcome::Eagain
    }
  } else {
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
  if wasm_live_handle(self.handle) {
    match frame {
      None =>
        @FfmpegRuntime.check(
          @FfmpegRuntime.wasm_call2(
            "mbt_wasm_avcodec_send_frame",
            self.handle,
            0,
          ),
        )
      Some(f) => {
        let (fh, fh_temp) = @AvUtil.wasm_borrow_frame(f)
        let rc = @FfmpegRuntime.wasm_call2(
          "mbt_wasm_avcodec_send_frame",
          self.handle,
          fh,
        )
        if fh_temp {
          wasm_close_slot("mbt_wasm_frame_close", fh)
        }
        @FfmpegRuntime.check(rc)
      }
    }
    return
  }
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
  if wasm_live_handle(self.handle) {
    let rc = @FfmpegRuntime.wasm_call1(
      "mbt_wasm_avcodec_receive_packet",
      self.handle,
    )
    match wasm_map_receive(rc) {
      1 => {
        let ph = @FfmpegRuntime.wasm_call0("mbt_wasm_last_handle")
        ReceivePacketOutcome::Packet(Packet::wasm_adopt(ph))
      }
      -1 => ReceivePacketOutcome::Eof
      _ => ReceivePacketOutcome::Eagain
    }
  } else {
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
    if self.channels > 0 {
      frame.set_channels(self.channels)
    }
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
  if wasm_live_handle(self.handle) {
    if params.width > 0 {
      wasm_sync(self, "mbt_wasm_avcodec_set_width", params.width)
    }
    if params.height > 0 {
      wasm_sync(self, "mbt_wasm_avcodec_set_height", params.height)
    }
    wasm_sync(self, "mbt_wasm_avcodec_set_pix_fmt", params.format)
    wasm_sync(self, "mbt_wasm_avcodec_set_sample_fmt", params.format)
    if params.sample_rate > 0 {
      wasm_sync(self, "mbt_wasm_avcodec_set_sample_rate", params.sample_rate)
    }
    if params.channels > 0 {
      wasm_sync(self, "mbt_wasm_avcodec_set_channels", params.channels)
    }
    @FfmpegRuntime.check(
      js_wasm_call3(
        "mbt_wasm_avcodec_set_bit_rate",
        self.handle,
        js_i64_lo(params.bit_rate),
        js_i64_hi(params.bit_rate),
      ),
    )
  }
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

///|
fn wasm_alloc_str(s : String) -> (Int32, Int32) {
  if s.is_empty() {
    return (0, 0)
  }
  let bytes = @utf8.encode(s)
  (@FfmpegRuntime.wasm_alloc_bytes(bytes), bytes.length())
}

///|
fn wasm_free_ptr(ptr : Int32) -> Unit {
  if ptr != 0 {
    @FfmpegRuntime.wasm_free(ptr)
  }
}

///|
fn require_wasm(op : String) -> Unit raise @FfmpegRuntime.FFmpegError {
  if !wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized(op)
  }
}

///|
pub struct BitstreamFilter {
  priv mut closed : Bool
  priv mut handle : Int32
}

///|
pub fn BitstreamFilter::exists(name : String) -> Bool {
  if !wasm_ready() {
    return false
  }
  let (ptr, len) = wasm_alloc_str(name)
  let rc = @FfmpegRuntime.wasm_call2("mbt_wasm_bsf_exists", ptr, len)
  wasm_free_ptr(ptr)
  rc == 1
}

///|
pub fn BitstreamFilter::new(
  name : String,
) -> BitstreamFilter raise @FfmpegRuntime.FFmpegError {
  require_wasm("AvCodec::BitstreamFilter::new")
  if name.is_empty() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let (ptr, len) = wasm_alloc_str(name)
  if ptr == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  let rc = @FfmpegRuntime.wasm_call2("mbt_wasm_bsf_new", ptr, len)
  wasm_free_ptr(ptr)
  { closed: false, handle: wasm_check_handle(rc), }
}

///|
pub fn BitstreamFilter::set_input_parameters(
  self : BitstreamFilter,
  params : CodecParameters,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || params.is_closed() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvCodec::BitstreamFilter::set_input_parameters")
  if !wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let extra = params.extradata()
  let ptr = if extra.length() == 0 {
    0
  } else {
    @FfmpegRuntime.wasm_alloc_bytes(extra)
  }
  if extra.length() > 0 && ptr == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  let rc = js_wasm_call7(
    "mbt_wasm_bsf_set_par_in",
    self.handle,
    params.codec_id(),
    params.width(),
    params.height(),
    params.format(),
    ptr,
    extra.length(),
  )
  wasm_free_ptr(ptr)
  @FfmpegRuntime.check(rc)
}

///|
pub fn BitstreamFilter::init(
  self : BitstreamFilter,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvCodec::BitstreamFilter::init")
  if !wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(
    @FfmpegRuntime.wasm_call1("mbt_wasm_bsf_init", self.handle),
  )
}

///|
pub fn BitstreamFilter::send_packet(
  self : BitstreamFilter,
  pkt : Packet,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || pkt.is_closed() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvCodec::BitstreamFilter::send_packet")
  if !wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let (ph, ph_temp) = pkt.wasm_borrow_handle()
  let rc = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_bsf_send_packet",
    self.handle,
    ph,
  )
  if ph_temp {
    wasm_close_slot("mbt_wasm_packet_close", ph)
  }
  @FfmpegRuntime.check(rc)
}

///|
pub fn BitstreamFilter::receive_packet(
  self : BitstreamFilter,
) -> ReceivePacketOutcome raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvCodec::BitstreamFilter::receive_packet")
  if !wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let rc = @FfmpegRuntime.wasm_call1("mbt_wasm_bsf_receive_packet", self.handle)
  if rc == @FfmpegRuntime.averror_eagain() {
    return ReceivePacketOutcome::Eagain
  }
  if rc == @FfmpegRuntime.averror_eof() {
    return ReceivePacketOutcome::Eof
  }
  @FfmpegRuntime.check(rc)
  let ph = @FfmpegRuntime.wasm_call0("mbt_wasm_last_handle")
  ReceivePacketOutcome::Packet(Packet::wasm_adopt(ph))
}

///|
pub fn BitstreamFilter::flush(
  self : BitstreamFilter,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvCodec::BitstreamFilter::flush")
  if !wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(
    @FfmpegRuntime.wasm_call1("mbt_wasm_bsf_flush", self.handle),
  )
}

///|
pub fn BitstreamFilter::close(self : BitstreamFilter) -> Unit {
  if wasm_live_handle(self.handle) {
    wasm_close_slot("mbt_wasm_bsf_close", self.handle)
  }
  self.handle = 0
  self.closed = true
}

///|
pub fn CodecContext::set_thread_count(
  self : CodecContext,
  count : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  if count < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  wasm_sync(self, "mbt_wasm_avcodec_set_thread_count", count)
  self.thread_count = count
}

///|
pub fn CodecContext::thread_count(self : CodecContext) -> Int32 {
  if self.closed {
    0
  } else if self.handle > 0 && @FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.wasm_call1("mbt_wasm_avcodec_thread_count", self.handle)
  } else {
    self.thread_count
  }
}

///|
pub fn CodecContext::set_thread_type(
  self : CodecContext,
  thread_type : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  if thread_type < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  wasm_sync(self, "mbt_wasm_avcodec_set_thread_type", thread_type)
  self.thread_type = thread_type
}

///|
pub fn CodecContext::thread_type(self : CodecContext) -> Int32 {
  if self.closed {
    0
  } else if self.handle > 0 && @FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.wasm_call1("mbt_wasm_avcodec_thread_type", self.handle)
  } else {
    self.thread_type
  }
}

///|
pub fn CodecContext::set_hw_device_ctx(
  self : CodecContext,
  dev : @AvUtil.HwDeviceContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  let dev_h = @AvUtil.wasm_hwdevice_handle(dev)
  if dev_h <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.handle <= 0 || !@FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enosys())
  }
  @FfmpegRuntime.check(
    @FfmpegRuntime.wasm_call2(
      "mbt_wasm_avcodec_set_hw_device_ctx",
      self.handle,
      dev_h,
    ),
  )
}

///|
pub fn CodecContext::set_hw_frames_ctx(
  self : CodecContext,
  frames : @AvUtil.HwFramesContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_writable(self)
  let frames_h = @AvUtil.wasm_hwframes_handle(frames)
  if frames_h <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.handle <= 0 || !@FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enosys())
  }
  @FfmpegRuntime.check(
    @FfmpegRuntime.wasm_call2(
      "mbt_wasm_avcodec_set_hw_frames_ctx",
      self.handle,
      frames_h,
    ),
  )
}

///|
pub fn CodecContext::hw_frames_ctx(
  self : CodecContext,
) -> @AvUtil.HwFramesContext? {
  if self.closed || self.handle <= 0 || !@FfmpegRuntime.is_wasm_ready() {
    return None
  }
  let h = @FfmpegRuntime.wasm_call1("mbt_wasm_avcodec_hw_frames_ctx", self.handle)
  if h <= 0 {
    None
  } else {
    Some(@AvUtil.wasm_adopt_hwframes(h))
  }
}

///|
pub fn Packet::side_data_types(self : Packet) -> Array[Int32] {
  if self.closed {
    return []
  }
  if self.has_live_wasm() && @FfmpegRuntime.is_wasm_ready() {
    let n = @FfmpegRuntime.wasm_call1("mbt_wasm_packet_side_data_count", self.wasm_handle)
    let out : Array[Int32] = []
    for i = 0; i < n; i = i + 1 {
      let t = @FfmpegRuntime.wasm_call2("mbt_wasm_packet_side_data_type_at", self.wasm_handle, i)
      if t >= 0 {
        out.push(t)
      }
    }
    return out
  }
  let out : Array[Int32] = []
  for entry in self.side_data {
    out.push(entry.0)
  }
  out
}

///|
pub fn Packet::side_data(self : Packet, data_type : Int32) -> Bytes? {
  if self.closed {
    return None
  }
  if self.has_live_wasm() && @FfmpegRuntime.is_wasm_ready() {
    let rc = @FfmpegRuntime.wasm_call2("mbt_wasm_packet_side_data_get", self.wasm_handle, data_type)
    if rc <= 0 {
      return None
    }
    let ptr = @FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_ptr")
    let len = @FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_len")
    let out = if ptr != 0 && len > 0 {
      @FfmpegRuntime.wasm_read_bytes(ptr, len)
    } else {
      b""
    }
    ignore(@FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_free"))
    return Some(out)
  }
  for entry in self.side_data {
    if entry.0 == data_type {
      return Some(entry.1)
    }
  }
  None
}

///|
pub fn Packet::add_side_data(
  self : Packet,
  data_type : Int32,
  data : Bytes,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.has_live_wasm() && @FfmpegRuntime.is_wasm_ready() {
    let ptr = if data.length() == 0 { 0 } else { @FfmpegRuntime.wasm_alloc_bytes(data) }
    if data.length() > 0 && ptr == 0 {
      @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
    }
    let rc = @FfmpegRuntime.wasm_call4("mbt_wasm_packet_add_side_data", self.wasm_handle, data_type, ptr, data.length())
    if ptr != 0 {
      @FfmpegRuntime.wasm_free(ptr)
    }
    @FfmpegRuntime.check(rc)
  }
  let next : Array[(Int32, Bytes)] = []
  for entry in self.side_data {
    if entry.0 != data_type {
      next.push(entry)
    }
  }
  next.push((data_type, js_packet_bytes_clone(data)))
  self.side_data = next
}

///|
pub fn CodecContext::decode_subtitle(
  self : CodecContext,
  pkt : Packet,
) -> Subtitle? raise @FfmpegRuntime.FFmpegError {
  if self.closed || !self.opened || pkt.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.handle > 0 && @FfmpegRuntime.is_wasm_ready() {
    let (ph, fresh) = pkt.wasm_borrow_handle()
    let rc = @FfmpegRuntime.wasm_call2("mbt_wasm_avcodec_decode_subtitle", self.handle, ph)
    if fresh {
      wasm_close_slot("mbt_wasm_packet_close", ph)
    }
    if rc < 0 {
      @FfmpegRuntime.check(rc)
    }
    if rc == 0 {
      return None
    }
    let ptr = @FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_ptr")
    let len = @FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_len")
    let raw = if ptr != 0 && len > 0 {
      @FfmpegRuntime.wasm_read_bytes(ptr, len)
    } else {
      b""
    }
    ignore(@FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_free"))
    return deserialize_subtitle(raw)
  }
  // Pure-JS text/ASS fallback for non-Wasm unit testing.
  let data = pkt.data()
  if data.length() == 0 {
    return None
  }
  let s = @utf8.decode_lossy(data)
  let is_ass = self.codec_id == AV_CODEC_ID_ASS
  let rect : SubtitleRect = {
    rect_type: if is_ass { SUBTITLE_ASS } else { SUBTITLE_TEXT },
    text: if is_ass { "" } else { s },
    ass: if is_ass { s } else { "" },
    x: 0,
    y: 0,
    w: 0,
    h: 0,
  }
  Some({ format: 1, start_display_time: 0U, end_display_time: 0U, pts: pkt.pts(), rects: [rect] })
}

///|
pub fn CodecContext::encode_subtitle(
  self : CodecContext,
  sub : Subtitle,
  max_size~ : Int32 = 65536,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  if self.closed || !self.opened || max_size <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.handle > 0 && @FfmpegRuntime.is_wasm_ready() {
    let payload = serialize_subtitle(sub)
    let ptr = if payload.length() == 0 { 0 } else { @FfmpegRuntime.wasm_alloc_bytes(payload) }
    if payload.length() > 0 && ptr == 0 {
      @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
    }
    let rc = @FfmpegRuntime.wasm_call4("mbt_wasm_avcodec_encode_subtitle", self.handle, ptr, payload.length(), max_size)
    if ptr != 0 {
      @FfmpegRuntime.wasm_free(ptr)
    }
    if rc < 0 {
      @FfmpegRuntime.check(rc)
    }
    let bptr = @FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_ptr")
    let blen = @FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_len")
    let out = if bptr != 0 && blen > 0 {
      @FfmpegRuntime.wasm_read_bytes(bptr, blen)
    } else {
      b""
    }
    ignore(@FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_free"))
    return out
  }
  // Pure-JS text/ASS fallback for non-Wasm unit testing.
  if sub.rects.length() == 0 {
    return b""
  }
  let r = sub.rects[0]
  let s = if !r.ass.is_empty() { r.ass } else { r.text }
  @utf8.encode(s)
}
