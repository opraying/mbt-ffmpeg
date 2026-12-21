///|
// JS/Wasm backend for opraying/ffmpeg/AvFormat.
//
// When `globalThis.__mbt_ffmpeg_wasm.ready` is true, demux/mux operations
// dispatch through the `mbt_wasm_*` handle-table C-ABI (positive int32
// slots stored on FormatContext / FormatOutputContext). Temporary packet
// and string buffers are freed before return. Path `FormatContext::open_path`
// / `FormatOutputContext::open_path` use Wasm MEMFS when the bridge is
// ready and raise `Unsupported` otherwise. When the bridge is not ready,
// fallible C-backed APIs raise NotInitialized after local validation
// (empty buffers still raise EINVAL).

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
extern "js" fn js_wasm_call4(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2, a3) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   return b.call(name, a0 | 0, a1 | 0, a2 | 0, a3 | 0) | 0;
  #| }

///|
extern "js" fn js_wasm_call5(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  a4 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2, a3, a4) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   return b.call(name, a0 | 0, a1 | 0, a2 | 0, a3 | 0, a4 | 0) | 0;
  #| }

///|
extern "js" fn js_wasm_call6(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  a4 : Int32,
  a5 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2, a3, a4, a5) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.call) return -38;
  #|   return b.call(name, a0, a1, a2, a3, a4, a5) | 0;
  #| }

///|
extern "js" fn js_wasm_call10(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  a4 : Int32,
  a5 : Int32,
  a6 : Int32,
  a7 : Int32,
  a8 : Int32,
  a9 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   return b.call(name, a0 | 0, a1 | 0, a2 | 0, a3 | 0, a4 | 0, a5 | 0, a6 | 0, a7 | 0, a8 | 0, a9 | 0) | 0;
  #| }

///|
extern "js" fn js_wasm_call_string1(name : String, a0 : Int32) -> String =
  #| (name, a0) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.callString !== "function") return "";
  #|   return String(b.callString(name, a0 | 0));
  #| }

///|
extern "js" fn js_wasm_call_string2(
  name : String,
  a0 : Int32,
  a1 : Int32,
) -> String =
  #| (name, a0, a1) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.callString !== "function") return "";
  #|   return String(b.callString(name, a0 | 0, a1 | 0));
  #| }

///|
extern "js" fn js_wasm_call_string3(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
) -> String =
  #| (name, a0, a1, a2) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.callString !== "function") return "";
  #|   return String(b.callString(name, a0 | 0, a1 | 0, a2 | 0));
  #| }

///|
extern "js" fn js_wasm_call_string4(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
) -> String =
  #| (name, a0, a1, a2, a3) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.callString !== "function") return "";
  #|   return String(b.callString(name, a0 | 0, a1 | 0, a2 | 0, a3 | 0));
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
fn wasm_ready() -> Bool {
  @FfmpegRuntime.is_wasm_ready()
}

///|
fn wasm_live_handle(handle : Int32) -> Bool {
  handle > 0 && wasm_ready()
}

///|
fn require_wasm(op : String) -> Unit raise @FfmpegRuntime.FFmpegError {
  if !wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized(op)
  }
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
fn wasm_take_blob(n : Int32) -> Bytes {
  if n <= 0 {
    return Bytes::make(0, b'\x00')
  }
  let ptr = @FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_ptr")
  let len = @FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_len")
  let out = @FfmpegRuntime.wasm_read_bytes(ptr, len)
  ignore(@FfmpegRuntime.wasm_call0("mbt_wasm_last_blob_free"))
  out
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
fn avformat_version() -> UInt32 {
  if wasm_ready() {
    @FfmpegRuntime.wasm_call0("mbt_wasm_avformat_version").reinterpret_as_uint()
  } else {
    0U
  }
}

///|
pub struct FormatContext {
  priv mut closed : Bool
  priv mut handle : Int32
  priv mut custom_io_id : Int32
}

///|
priv struct OutStreamVideo {
  width : Int32
  height : Int32
  tb_num : Int64
  tb_den : Int64
}

///|
fn empty_out_video() -> OutStreamVideo {
  { width: 0, height: 0, tb_num: 1L, tb_den: 1L, }
}

///|
fn empty_video_slots() -> Array[OutStreamVideo] {
  []
}

///|
pub struct FormatOutputContext {
  priv mut closed : Bool
  priv mut handle : Int32
  priv mut custom_io_id : Int32
  priv mut scratch_pkt : Int32
  priv mut video : Array[OutStreamVideo]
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
  require_wasm("AvFormat::open_input_bytes")
  if data.length() == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let ptr = @FfmpegRuntime.wasm_alloc_bytes(data)
  if ptr == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  let (hptr, hlen) = wasm_alloc_str(format_hint)
  let rc = js_wasm_call4(
    "mbt_wasm_open_input_bytes",
    ptr,
    data.length(),
    hptr,
    hlen,
  )
  wasm_free_ptr(ptr)
  wasm_free_ptr(hptr)
  { closed: false, handle: wasm_check_handle(rc), custom_io_id: 0, }
}

///|
pub fn open_output_path(
  _path : Bytes,
) -> FormatOutputContext raise @FfmpegRuntime.FFmpegError {
  let ctx : FormatOutputContext = {
    closed: false,
    handle: 0,
    custom_io_id: 0,
    scratch_pkt: 0,
    video: empty_video_slots(),
  }
  ctx.close()
  raise @FfmpegRuntime.FFmpegError::not_initialized(
    "AvFormat::open_output_path",
  )
}

///|
pub fn open_output_bytes(
  format_name : String,
) -> FormatOutputContext raise @FfmpegRuntime.FFmpegError {
  require_wasm("AvFormat::open_output_bytes")
  let (ptr, len) = wasm_alloc_str(format_name)
  if format_name.length() > 0 && ptr == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  let rc = @FfmpegRuntime.wasm_call2("mbt_wasm_open_output_bytes", ptr, len)
  wasm_free_ptr(ptr)
  {
    closed: false,
    handle: wasm_check_handle(rc),
    custom_io_id: 0,
    scratch_pkt: 0,
    video: empty_video_slots(),
  }
}

///|
pub fn FormatContext::close(self : FormatContext) -> Unit {
  if wasm_live_handle(self.handle) {
    wasm_close_slot("mbt_wasm_close_input", self.handle)
  }
  if self.custom_io_id > 0 {
    js_unregister_custom_io(self.custom_io_id)
    self.custom_io_id = 0
  }
  self.handle = 0
  self.closed = true
}

///|
pub fn FormatContext::stream_count(self : FormatContext) -> Int32 {
  if self.closed || !wasm_live_handle(self.handle) {
    0
  } else {
    @FfmpegRuntime.wasm_call1("mbt_wasm_fmt_stream_count", self.handle)
  }
}

///|
pub fn FormatContext::format_name(self : FormatContext) -> String? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  let s = js_wasm_call_string1("mbt_wasm_fmt_format_name", self.handle)
  if s.is_empty() {
    None
  } else {
    Some(s)
  }
}

///|
pub fn FormatContext::stream_codec_name(
  self : FormatContext,
  index : Int32,
) -> String? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  let s = js_wasm_call_string2(
    "mbt_wasm_fmt_stream_codec_name",
    self.handle,
    index,
  )
  if s.is_empty() {
    None
  } else {
    Some(s)
  }
}

///|
pub fn FormatContext::stream_codec_id(
  self : FormatContext,
  index : Int32,
) -> Int32? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  let id = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_fmt_stream_codec_id",
    self.handle,
    index,
  )
  if id <= 0 {
    None
  } else {
    Some(id)
  }
}

///|
pub fn FormatContext::stream_width(
  self : FormatContext,
  index : Int32,
) -> Int32? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let w = @FfmpegRuntime.wasm_call2(
      "mbt_wasm_fmt_stream_width",
      self.handle,
      index,
    )
    if w <= 0 {
      None
    } else {
      Some(w)
    }
  }
}

///|
pub fn FormatContext::stream_height(
  self : FormatContext,
  index : Int32,
) -> Int32? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  if index < 0 || index >= self.stream_count() {
    None
  } else {
    let h = @FfmpegRuntime.wasm_call2(
      "mbt_wasm_fmt_stream_height",
      self.handle,
      index,
    )
    if h <= 0 {
      None
    } else {
      Some(h)
    }
  }
}

///|
pub fn FormatContext::stream_media_type(
  self : FormatContext,
  index : Int32,
) -> Int32? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  let t = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_fmt_stream_media_type",
    self.handle,
    index,
  )
  if t == -1000 {
    None
  } else {
    Some(t)
  }
}

///|
pub fn FormatContext::stream_duration(
  self : FormatContext,
  index : Int32,
) -> Int64? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  let rc = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_fmt_stream_duration",
    self.handle,
    index,
  )
  if rc < 0 {
    return None
  }
  let d = wasm_last_i64()
  if d < 0L {
    None
  } else {
    Some(d)
  }
}

///|
pub fn FormatContext::duration(self : FormatContext) -> Int64? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  let rc = @FfmpegRuntime.wasm_call1("mbt_wasm_fmt_duration", self.handle)
  if rc < 0 {
    return None
  }
  let d = wasm_last_i64()
  if d < 0L {
    None
  } else {
    Some(d)
  }
}

///|
pub fn FormatContext::stream_time_base(
  self : FormatContext,
  index : Int32,
) -> @AvUtil.Rational? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  let num = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_fmt_stream_time_base_num",
    self.handle,
    index,
  )
  let den = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_fmt_stream_time_base_den",
    self.handle,
    index,
  )
  if den == 0 {
    None
  } else {
    Some(@AvUtil.Rational::new(num.to_int64(), den.to_int64()))
  }
}

///|
pub fn FormatContext::stream_nb_frames(
  self : FormatContext,
  index : Int32,
) -> Int64? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  let rc = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_fmt_stream_nb_frames",
    self.handle,
    index,
  )
  if rc < 0 {
    None
  } else {
    Some(wasm_last_i64())
  }
}

///|
pub fn FormatContext::stream_avg_frame_rate(
  self : FormatContext,
  index : Int32,
) -> @AvUtil.Rational? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  let num = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_fmt_stream_avg_frame_rate_num",
    self.handle,
    index,
  )
  let den = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_fmt_stream_avg_frame_rate_den",
    self.handle,
    index,
  )
  if den == 0 {
    None
  } else {
    Some(@AvUtil.Rational::new(num.to_int64(), den.to_int64()))
  }
}

///|
pub fn FormatContext::stream_metadata_get(
  self : FormatContext,
  index : Int32,
  key : String,
) -> String? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  let (kptr, klen) = wasm_alloc_str(key)
  let s = js_wasm_call_string4(
    "mbt_wasm_fmt_stream_metadata_get",
    self.handle,
    index,
    kptr,
    klen,
  )
  wasm_free_ptr(kptr)
  if s.is_empty() {
    None
  } else {
    Some(s)
  }
}

///|
pub fn FormatContext::stream_metadata(
  self : FormatContext,
  index : Int32,
) -> @AvUtil.Dictionary {
  let dict = @AvUtil.Dictionary::new()
  if self.closed || !wasm_live_handle(self.handle) {
    return dict
  }
  let n = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_fmt_stream_metadata_count",
    self.handle,
    index,
  )
  if n <= 0 {
    return dict
  }
  for i in 0..<n.to_int() {
    let key = js_wasm_call_string3(
      "mbt_wasm_fmt_stream_metadata_key",
      self.handle,
      index,
      i,
    )
    let value = js_wasm_call_string3(
      "mbt_wasm_fmt_stream_metadata_value",
      self.handle,
      index,
      i,
    )
    if !key.is_empty() {
      dict.set(key, value) catch {
        _ => ()
      }
    }
  }
  dict
}

///|
pub fn FormatContext::find_best_stream(
  self : FormatContext,
  media_type : Int32,
) -> Int32? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  let idx = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_fmt_find_best_stream",
    self.handle,
    media_type,
  )
  if idx < 0 {
    None
  } else {
    Some(idx)
  }
}

///|
pub fn FormatContext::seek_frame(
  self : FormatContext,
  stream_index : Int32,
  timestamp : Int64,
  flags : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::seek_frame")
  if !wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(
    js_wasm_call5(
      "mbt_wasm_seek_frame",
      self.handle,
      stream_index,
      js_i64_lo(timestamp),
      js_i64_hi(timestamp),
      flags,
    ),
  )
}

///|
pub fn FormatContext::read_packet(
  self : FormatContext,
) -> @AvCodec.Packet? raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    return None
  }
  require_wasm("AvFormat::read_packet")
  if !wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let rc = @FfmpegRuntime.wasm_call1("mbt_wasm_read_packet", self.handle)
  if rc == @FfmpegRuntime.averror_eof() {
    return None
  }
  @FfmpegRuntime.check(rc)
  let ph = @FfmpegRuntime.wasm_call0("mbt_wasm_last_handle")
  Some(@AvCodec.Packet::wasm_adopt(ph))
}

///|
pub fn FormatOutputContext::close(self : FormatOutputContext) -> Unit {
  if wasm_live_handle(self.scratch_pkt) {
    wasm_close_slot("mbt_wasm_packet_close", self.scratch_pkt)
  }
  self.scratch_pkt = 0
  if wasm_live_handle(self.handle) {
    wasm_close_slot("mbt_wasm_close_output", self.handle)
  }
  if self.custom_io_id > 0 {
    js_unregister_custom_io(self.custom_io_id)
    self.custom_io_id = 0
  }
  self.handle = 0
  self.closed = true
  self.video = empty_video_slots()
}

///|
pub fn FormatOutputContext::stream_count(self : FormatOutputContext) -> Int32 {
  if self.closed || !wasm_live_handle(self.handle) {
    0
  } else {
    @FfmpegRuntime.wasm_call1("mbt_wasm_fmt_output_stream_count", self.handle)
  }
}

///|
pub fn FormatOutputContext::format_name(self : FormatOutputContext) -> String? {
  if self.closed || !wasm_live_handle(self.handle) {
    return None
  }
  let s = js_wasm_call_string1("mbt_wasm_fmt_output_format_name", self.handle)
  if s.is_empty() {
    None
  } else {
    Some(s)
  }
}

///|
fn require_output_open(
  target : FormatOutputContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if target.closed || !wasm_live_handle(target.handle) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
}

///|
fn FormatOutputContext::ensure_video_slot(
  self : FormatOutputContext,
  index : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if index < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let i = index.to_int()
  while self.video.length() <= i {
    self.video.push(empty_out_video())
  }
}

///|
pub fn FormatOutputContext::add_stream(
  self : FormatOutputContext,
  codec_id : Int32,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::add_stream")
  require_output_open(self)
  let idx = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_add_stream",
    self.handle,
    codec_id,
  )
  @FfmpegRuntime.check(idx)
  self.ensure_video_slot(idx)
  idx
}

///|
pub fn FormatOutputContext::copy_parameters_from(
  self : FormatOutputContext,
  dst_index : Int32,
  src : FormatContext,
  src_index : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::copy_parameters_from")
  require_output_open(self)
  if src.closed || !wasm_live_handle(src.handle) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(
    js_wasm_call4(
      "mbt_wasm_copy_parameters",
      self.handle,
      dst_index,
      src.handle,
      src_index,
    ),
  )
}

///|
pub fn FormatOutputContext::set_stream_time_base(
  self : FormatOutputContext,
  index : Int32,
  time_base : @AvUtil.Rational,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::set_stream_time_base")
  require_output_open(self)
  @FfmpegRuntime.check(
    js_wasm_call4(
      "mbt_wasm_set_stream_time_base",
      self.handle,
      index,
      time_base.num.to_int(),
      time_base.den.to_int(),
    ),
  )
  if index >= 0 {
    self.ensure_video_slot(index)
    let prev = self.video[index.to_int()]
    self.video[index.to_int()] = {
      width: prev.width,
      height: prev.height,
      tb_num: time_base.num,
      tb_den: time_base.den,
    }
  }
}

///|
pub fn FormatOutputContext::set_stream_audio(
  self : FormatOutputContext,
  index : Int32,
  sample_rate : Int32,
  channels : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::set_stream_audio")
  require_output_open(self)
  @FfmpegRuntime.check(
    js_wasm_call4(
      "mbt_wasm_set_stream_audio",
      self.handle,
      index,
      sample_rate,
      channels,
    ),
  )
}

///|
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
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::set_stream_video")
  require_output_open(self)
  if width <= 0 ||
    height <= 0 ||
    time_base_num <= 0 ||
    time_base_den <= 0 ||
    bit_rate < 0L {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if index < 0 || index >= self.stream_count() || codec_id < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(
    js_wasm_call10(
      "mbt_wasm_set_stream_video",
      self.handle,
      index,
      codec_id,
      width,
      height,
      pix_fmt,
      time_base_num,
      time_base_den,
      js_i64_lo(bit_rate),
      js_i64_hi(bit_rate),
    ),
  )
  self.ensure_video_slot(index)
  self.video[index.to_int()] = {
    width,
    height,
    tb_num: time_base_num.to_int64(),
    tb_den: time_base_den.to_int64(),
  }
}

///|
pub fn FormatOutputContext::set_stream_extradata(
  self : FormatOutputContext,
  index : Int32,
  data : Bytes,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::set_stream_extradata")
  require_output_open(self)
  if index < 0 || index >= self.stream_count() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let ptr = if data.length() == 0 {
    0
  } else {
    @FfmpegRuntime.wasm_alloc_bytes(data)
  }
  if data.length() > 0 && ptr == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  let rc = js_wasm_call4(
    "mbt_wasm_set_stream_extradata",
    self.handle,
    index,
    ptr,
    data.length(),
  )
  wasm_free_ptr(ptr)
  @FfmpegRuntime.check(rc)
  self.ensure_video_slot(index)
}

///|
pub fn FormatOutputContext::copy_codec_parameters(
  self : FormatOutputContext,
  index : Int32,
  params : @AvCodec.CodecParameters,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::copy_codec_parameters")
  require_output_open(self)
  if index < 0 || index >= self.stream_count() || params.is_closed() {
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
  let rc = js_wasm_call10(
    "mbt_wasm_copy_codec_parameters",
    self.handle,
    index,
    params.codec_id(),
    params.width(),
    params.height(),
    params.format(),
    ptr,
    extra.length(),
    js_i64_lo(params.bit_rate()),
    js_i64_hi(params.bit_rate()),
  )
  wasm_free_ptr(ptr)
  @FfmpegRuntime.check(rc)
  self.ensure_video_slot(index)
  let prev = self.video[index.to_int()]
  self.video[index.to_int()] = {
    width: params.width(),
    height: params.height(),
    tb_num: prev.tb_num,
    tb_den: prev.tb_den,
  }
}

///|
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
pub fn FormatOutputContext::set_stream_codec_parameters(
  self : FormatOutputContext,
  index : Int32,
  params : @AvCodec.CodecParameters,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.copy_codec_parameters(index, params)
}

///|
pub fn FormatOutputContext::stream_width(
  self : FormatOutputContext,
  index : Int32,
) -> Int32? {
  if self.closed || index < 0 {
    return None
  }
  if wasm_live_handle(self.handle) {
    let w = @FfmpegRuntime.wasm_call2(
      "mbt_wasm_fmt_output_stream_width",
      self.handle,
      index,
    )
    if w > 0 {
      return Some(w)
    }
  }
  let i = index.to_int()
  if i >= self.video.length() {
    None
  } else {
    let w = self.video[i].width
    if w <= 0 {
      None
    } else {
      Some(w)
    }
  }
}

///|
pub fn FormatOutputContext::stream_height(
  self : FormatOutputContext,
  index : Int32,
) -> Int32? {
  if self.closed || index < 0 {
    return None
  }
  if wasm_live_handle(self.handle) {
    let h = @FfmpegRuntime.wasm_call2(
      "mbt_wasm_fmt_output_stream_height",
      self.handle,
      index,
    )
    if h > 0 {
      return Some(h)
    }
  }
  let i = index.to_int()
  if i >= self.video.length() {
    None
  } else {
    let h = self.video[i].height
    if h <= 0 {
      None
    } else {
      Some(h)
    }
  }
}

///|
pub fn FormatOutputContext::stream_time_base(
  self : FormatOutputContext,
  index : Int32,
) -> @AvUtil.Rational? {
  if self.closed || index < 0 {
    return None
  }
  let i = index.to_int()
  if i >= self.video.length() {
    None
  } else {
    let den = self.video[i].tb_den
    if den == 0L {
      None
    } else {
      Some(@AvUtil.Rational::new(self.video[i].tb_num, den))
    }
  }
}

///|
pub fn FormatOutputContext::write_header(
  self : FormatOutputContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::write_header")
  require_output_open(self)
  @FfmpegRuntime.check(
    @FfmpegRuntime.wasm_call1("mbt_wasm_write_header", self.handle),
  )
}

///|
pub fn FormatOutputContext::write_packet(
  self : FormatOutputContext,
  pkt : @AvCodec.Packet,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::write_packet")
  require_output_open(self)
  let (ph, ph_temp) = pkt.wasm_borrow_handle()
  let rc = @FfmpegRuntime.wasm_call2("mbt_wasm_write_packet", self.handle, ph)
  if ph_temp {
    wasm_close_slot("mbt_wasm_packet_close", ph)
  }
  @FfmpegRuntime.check(rc)
}

///|
pub fn FormatOutputContext::interleaved_write_frame(
  self : FormatOutputContext,
  pkt : @AvCodec.Packet,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::interleaved_write_frame")
  require_output_open(self)
  let (ph, ph_temp) = pkt.wasm_borrow_handle()
  let rc = @FfmpegRuntime.wasm_call2(
    "mbt_wasm_interleaved_write_frame",
    self.handle,
    ph,
  )
  if ph_temp {
    wasm_close_slot("mbt_wasm_packet_close", ph)
  }
  @FfmpegRuntime.check(rc)
}

///|
pub fn FormatOutputContext::write_trailer(
  self : FormatOutputContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::write_trailer")
  require_output_open(self)
  @FfmpegRuntime.check(
    @FfmpegRuntime.wasm_call1("mbt_wasm_write_trailer", self.handle),
  )
}

///|
pub fn FormatOutputContext::finalize(
  self : FormatOutputContext,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::finalize")
  require_output_open(self)
  let n = @FfmpegRuntime.wasm_call1("mbt_wasm_finalize_output", self.handle)
  if wasm_live_handle(self.scratch_pkt) {
    wasm_close_slot("mbt_wasm_packet_close", self.scratch_pkt)
  }
  self.scratch_pkt = 0
  if self.custom_io_id > 0 {
    js_unregister_custom_io(self.custom_io_id)
    self.custom_io_id = 0
  }
  self.handle = 0
  self.closed = true
  self.video = empty_video_slots()
  @FfmpegRuntime.check(n)
  wasm_take_blob(n)
}

///|
/// Open a media file/URL via Wasm MEMFS (`avformat_open_input`).
/// Raises `Unsupported` when the Wasm bridge is not loaded.
pub fn FormatContext::open_path(
  path : String,
) -> FormatContext raise @FfmpegRuntime.FFmpegError {
  if path.is_empty() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::unsupported(
      "AvFormat::open_path (Wasm MEMFS)",
    )
  }
  let (ptr, len) = wasm_alloc_str(path)
  if ptr == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  let rc = @FfmpegRuntime.wasm_call2("mbt_wasm_open_input_path", ptr, len)
  wasm_free_ptr(ptr)
  { closed: false, handle: wasm_check_handle(rc), custom_io_id: 0, }
}

///|
/// Open a muxer at `path` via Wasm MEMFS. Empty `format_name` guesses
/// from the path extension. Raises `Unsupported` without the Wasm bridge.
pub fn FormatOutputContext::open_path(
  path : String,
  format_name~ : String = "",
) -> FormatOutputContext raise @FfmpegRuntime.FFmpegError {
  if path.is_empty() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::unsupported(
      "AvFormat::open_path (Wasm MEMFS)",
    )
  }
  let (pptr, plen) = wasm_alloc_str(path)
  if pptr == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  let (fptr, flen) = wasm_alloc_str(format_name)
  let rc = js_wasm_call4("mbt_wasm_open_output_path", pptr, plen, fptr, flen)
  wasm_free_ptr(pptr)
  wasm_free_ptr(fptr)
  {
    closed: false,
    handle: wasm_check_handle(rc),
    custom_io_id: 0,
    scratch_pkt: 0,
    video: empty_video_slots(),
  }
}

///|
/// Install `AVIOInterruptCB` so blocking reads abort after `timeout_ms`.
/// `0` disables the timer. Raises `EINVAL` when the context is closed.
pub fn FormatContext::set_timeout_ms(
  self : FormatContext,
  timeout_ms : Int64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || timeout_ms < 0L {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("AvFormat::set_timeout_ms")
  if !wasm_live_handle(self.handle) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(
    js_wasm_call3(
      "mbt_wasm_set_timeout_ms",
      self.handle,
      js_i64_lo(timeout_ms),
      js_i64_hi(timeout_ms),
    ),
  )
}

///|
fn output_set_metadata_wasm(
  ctx : FormatOutputContext,
  op : String,
  index : Int32,
  key : String,
  value : String,
  stream : Bool,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if ctx.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm(op)
  require_output_open(ctx)
  let (kptr, klen) = wasm_alloc_str(key)
  let (vptr, vlen) = wasm_alloc_str(value)
  let rc = if stream {
    js_wasm_call6(
      "mbt_wasm_fmt_output_set_stream_metadata",
      ctx.handle,
      index,
      kptr,
      klen,
      vptr,
      vlen,
    )
  } else {
    @FfmpegRuntime.wasm_call5(
      "mbt_wasm_fmt_output_set_metadata",
      ctx.handle,
      kptr,
      klen,
      vptr,
      vlen,
    )
  }
  wasm_free_ptr(kptr)
  wasm_free_ptr(vptr)
  @FfmpegRuntime.check(rc)
}

///|
/// Set one container-level metadata tag (`AVFormatContext.metadata`) on a
/// muxer. Call before `write_header`; which tags survive depends on the
/// container (MP4/Matroska/WAV keep `title`, ...).
pub fn FormatOutputContext::set_metadata(
  ctx : FormatOutputContext,
  key : String,
  value : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  output_set_metadata_wasm(ctx, "AvFormat::set_metadata", 0, key, value, false)
}

///|
/// Set one stream-level metadata tag (`AVStream.metadata`) on muxer
/// stream `index`. Call before `write_header`.
pub fn FormatOutputContext::set_stream_metadata(
  ctx : FormatOutputContext,
  index : Int32,
  key : String,
  value : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  output_set_metadata_wasm(
    ctx, "AvFormat::set_stream_metadata", index, key, value, true,
  )
}

///|
/// Write every entry of `dict` as container-level metadata. `dict` stays
/// owned by the caller (close it yourctx).
pub fn FormatOutputContext::set_metadata_dict(
  ctx : FormatOutputContext,
  dict : @AvUtil.Dictionary,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  for entry in dict.entries() {
    ctx.set_metadata(entry.0, entry.1)
  }
}

///|
/// Write every entry of `dict` as stream-level metadata on stream `index`.
pub fn FormatOutputContext::set_stream_metadata_dict(
  ctx : FormatOutputContext,
  index : Int32,
  dict : @AvUtil.Dictionary,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  for entry in dict.entries() {
    ctx.set_stream_metadata(index, entry.0, entry.1)
  }
}

///|
/// Look up one container-level metadata entry (`AVFormatContext.metadata`).
pub fn FormatContext::metadata_get(
  ctx : FormatContext,
  key : String,
) -> String? {
  if ctx.closed || !wasm_live_handle(ctx.handle) {
    return None
  }
  let (kptr, klen) = wasm_alloc_str(key)
  let s = js_wasm_call_string3(
    "mbt_wasm_fmt_metadata_get",
    ctx.handle,
    kptr,
    klen,
  )
  wasm_free_ptr(kptr)
  if s.is_empty() {
    None
  } else {
    Some(s)
  }
}

///|
/// Copy container-level metadata into a fresh `@AvUtil.Dictionary` (owned).
pub fn FormatContext::metadata(ctx : FormatContext) -> @AvUtil.Dictionary {
  let dict = @AvUtil.Dictionary::new()
  if ctx.closed || !wasm_live_handle(ctx.handle) {
    return dict
  }
  let n = @FfmpegRuntime.wasm_call1("mbt_wasm_fmt_metadata_count", ctx.handle)
  for i in 0..<n {
    let key = js_wasm_call_string2("mbt_wasm_fmt_metadata_key", ctx.handle, i)
    let value = js_wasm_call_string2(
      "mbt_wasm_fmt_metadata_value",
      ctx.handle,
      i,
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
extern "js" fn js_wasm_call11(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  a4 : Int32,
  a5 : Int32,
  a6 : Int32,
  a7 : Int32,
  a8 : Int32,
  a9 : Int32,
  a10 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.call) return -38;
  #|   return b.call(name, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10) | 0;
  #| }

///|
pub fn FormatContext::chapters(self : FormatContext) -> Array[Chapter] {
  if self.closed || self.handle <= 0 || !@FfmpegRuntime.is_wasm_ready() {
    return []
  }
  let n = @FfmpegRuntime.wasm_call1("mbt_wasm_fmt_chapter_count", self.handle)
  let out : Array[Chapter] = []
  for i = 0; i < n; i = i + 1 {
    ignore(@FfmpegRuntime.wasm_call2("mbt_wasm_fmt_chapter_id", self.handle, i))
    let id = wasm_last_i64()
    let tb_num = @FfmpegRuntime.wasm_call2(
      "mbt_wasm_fmt_chapter_tb_num",
      self.handle,
      i,
    )
    let tb_den = @FfmpegRuntime.wasm_call2(
      "mbt_wasm_fmt_chapter_tb_den",
      self.handle,
      i,
    )
    ignore(
      @FfmpegRuntime.wasm_call2("mbt_wasm_fmt_chapter_start", self.handle, i),
    )
    let start = wasm_last_i64()
    ignore(
      @FfmpegRuntime.wasm_call2("mbt_wasm_fmt_chapter_end", self.handle, i),
    )
    let end = wasm_last_i64()
    let mcnt = @FfmpegRuntime.wasm_call2(
      "mbt_wasm_fmt_chapter_metadata_count",
      self.handle,
      i,
    )
    let meta : Array[(String, String)] = []
    for j = 0; j < mcnt; j = j + 1 {
      let k = js_wasm_call_string3(
        "mbt_wasm_fmt_chapter_metadata_key",
        self.handle,
        i,
        j,
      )
      let v = js_wasm_call_string3(
        "mbt_wasm_fmt_chapter_metadata_value",
        self.handle,
        i,
        j,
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
pub fn FormatOutputContext::add_chapter(
  self : FormatOutputContext,
  id : Int64,
  time_base : @AvUtil.Rational,
  start : Int64,
  end : Int64,
  title~ : String = "",
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_wasm("AvFormat::add_chapter")
  if self.closed || self.handle <= 0 || time_base.num <= 0 || time_base.den <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let (tptr, tlen) = wasm_alloc_str(title)
  let rc = js_wasm_call11(
    "mbt_wasm_fmt_output_add_chapter",
    self.handle,
    js_i64_lo(id),
    js_i64_hi(id),
    time_base.num.to_int(),
    time_base.den.to_int(),
    js_i64_lo(start),
    js_i64_hi(start),
    js_i64_lo(end),
    js_i64_hi(end),
    tptr,
    tlen,
  )
  wasm_free_ptr(tptr)
  @FfmpegRuntime.check(rc)
}

///|
let js_custom_io_next_id : Ref[Int32] = { val: 1, }

///|
extern "js" fn js_register_custom_io_read(
  io_id : Int32,
  read_cb : (Int32) -> Bytes,
  has_seek : Bool,
  seek_cb : (Int64, Int32) -> Int64,
) -> Unit =
  #| (ioId, readCb, hasSeek, seekCb) => {
  #|   const m = (globalThis.__mbt_ffmpeg_custom_io ||= new Map());
  #|   m.set(ioId | 0, { read: readCb, seek: hasSeek ? seekCb : null });
  #| }

///|
extern "js" fn js_register_custom_io_write(
  io_id : Int32,
  write_cb : (Bytes) -> Int32,
  has_seek : Bool,
  seek_cb : (Int64, Int32) -> Int64,
) -> Unit =
  #| (ioId, writeCb, hasSeek, seekCb) => {
  #|   const m = (globalThis.__mbt_ffmpeg_custom_io ||= new Map());
  #|   m.set(ioId | 0, { write: writeCb, seek: hasSeek ? seekCb : null });
  #| }

///|
extern "js" fn js_unregister_custom_io(io_id : Int32) -> Unit =
  #| (ioId) => {
  #|   const m = globalThis.__mbt_ffmpeg_custom_io;
  #|   if (m) m.delete(ioId | 0);
  #| }

///|
pub fn FormatContext::open_custom_io(
  read_cb : (Int32) -> Bytes,
  seek_cb? : (Int64, Int32) -> Int64,
  format_name~ : String = "",
  buffer_size~ : Int32 = 32768,
) -> FormatContext raise @FfmpegRuntime.FFmpegError {
  require_wasm("AvFormat::open_custom_io")
  if buffer_size <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let io_id = js_custom_io_next_id.val
  js_custom_io_next_id.val = io_id + 1
  let has_seek = match seek_cb {
    Some(_) => true
    None => false
  }
  let sfn = match seek_cb {
    Some(f) => f
    None => fn(_off, _whence) { @FfmpegRuntime.averror_enosys().to_int64() }
  }
  js_register_custom_io_read(io_id, read_cb, has_seek, sfn)
  let (fptr, flen) = wasm_alloc_str(format_name)
  let rc = @FfmpegRuntime.wasm_call5(
    "mbt_wasm_open_input_custom_io",
    io_id,
    if has_seek {
      1
    } else {
      0
    },
    fptr,
    flen,
    buffer_size,
  )
  wasm_free_ptr(fptr)
  if rc <= 0 {
    js_unregister_custom_io(io_id)
    @FfmpegRuntime.check(
      if rc < 0 {
        rc
      } else {
        @FfmpegRuntime.averror_enomem()
      },
    )
  }
  { closed: false, handle: rc, custom_io_id: io_id, }
}

///|
pub fn FormatOutputContext::open_custom_io(
  format_name : String,
  write_cb : (Bytes) -> Int32,
  seek_cb? : (Int64, Int32) -> Int64,
  buffer_size~ : Int32 = 32768,
) -> FormatOutputContext raise @FfmpegRuntime.FFmpegError {
  require_wasm("AvFormat::open_output_custom_io")
  if format_name.is_empty() || buffer_size <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let io_id = js_custom_io_next_id.val
  js_custom_io_next_id.val = io_id + 1
  let has_seek = match seek_cb {
    Some(_) => true
    None => false
  }
  let sfn = match seek_cb {
    Some(f) => f
    None => fn(_off, _whence) { @FfmpegRuntime.averror_enosys().to_int64() }
  }
  js_register_custom_io_write(io_id, write_cb, has_seek, sfn)
  let (fptr, flen) = wasm_alloc_str(format_name)
  let rc = @FfmpegRuntime.wasm_call5(
    "mbt_wasm_open_output_custom_io",
    fptr,
    flen,
    io_id,
    if has_seek {
      1
    } else {
      0
    },
    buffer_size,
  )
  wasm_free_ptr(fptr)
  if rc <= 0 {
    js_unregister_custom_io(io_id)
    @FfmpegRuntime.check(
      if rc < 0 {
        rc
      } else {
        @FfmpegRuntime.averror_enomem()
      },
    )
  }
  {
    closed: false,
    handle: rc,
    custom_io_id: io_id,
    scratch_pkt: 0,
    video: empty_video_slots(),
  }
}
