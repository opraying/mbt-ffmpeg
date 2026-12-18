///|
// JS/Wasm backend for opraying/ffmpeg/AvUtil.
//
// Pure types (Rational, Dictionary, Frame, AudioFifo) work directly on JS
// without Wasm. When `globalThis.__mbt_ffmpeg_wasm.ready` is true, version
// / configuration / license / strerror and pixel/sample format lookups
// dispatch through the `mbt_wasm_avutil_*` C-ABI exports. Temporary
// `allocBytes` buffers are always `free`d.

///|
extern "js" fn js_avutil_call0(name : String) -> Int32 =
  #| (name) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   try { return b.call(name) | 0; }
  #|   catch { return -1347179086; }
  #| }

///|
extern "js" fn js_avutil_call1(name : String, a0 : Int32) -> Int32 =
  #| (name, a0) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   try { return b.call(name, a0 | 0) | 0; }
  #|   catch { return -1347179086; }
  #| }

///|
extern "js" fn js_avutil_call2(name : String, a0 : Int32, a1 : Int32) -> Int32 =
  #| (name, a0, a1) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   try { return b.call(name, a0 | 0, a1 | 0) | 0; }
  #|   catch { return -1347179086; }
  #| }

///|
extern "js" fn js_avutil_call3(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   try { return b.call(name, a0 | 0, a1 | 0, a2 | 0) | 0; }
  #|   catch { return -1347179086; }
  #| }

///|
extern "js" fn js_avutil_call_string0(name : String) -> String =
  #| (name) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.callString !== "function") return "";
  #|   try { return String(b.callString(name)); }
  #|   catch { return ""; }
  #| }

///|
extern "js" fn js_avutil_call_string1(name : String, a0 : Int32) -> String =
  #| (name, a0) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.callString !== "function") return "";
  #|   try { return String(b.callString(name, a0 | 0)); }
  #|   catch { return ""; }
  #| }

///|
fn avutil_version() -> UInt32 {
  if @FfmpegRuntime.is_wasm_ready() {
    let v = js_avutil_call0("mbt_wasm_avutil_version")
    if v == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
      0U
    } else {
      v.reinterpret_as_uint()
    }
  } else {
    0U
  }
}

///|
/// FFmpeg configure string (from Wasm libavutil when initialized, else a
/// descriptive placeholder).
pub fn configuration() -> Bytes {
  if @FfmpegRuntime.is_wasm_ready() {
    let s = js_avutil_call_string0("mbt_wasm_avutil_configuration")
    if !s.is_empty() {
      return @utf8.encode(s)
    }
  }
  @utf8.encode("js-wasm (uninitialized)")
}

///|
/// libavutil license string (from Wasm when initialized).
pub fn license() -> Bytes {
  if @FfmpegRuntime.is_wasm_ready() {
    let s = js_avutil_call_string0("mbt_wasm_avutil_license")
    if !s.is_empty() {
      return @utf8.encode(s)
    }
  }
  @utf8.encode("js-wasm (uninitialized)")
}

///|
fn avutil_strerror_live(code : Int32) -> String {
  if @FfmpegRuntime.is_wasm_ready() {
    js_avutil_call_string1("mbt_wasm_strerror", code)
  } else {
    ""
  }
}

///|
fn with_name_bytes(name : String, f : (Int32, Int32) -> Int32) -> Int32? {
  if !@FfmpegRuntime.is_wasm_ready() {
    return None
  }
  let encoded = @utf8.encode(name)
  if encoded.length() == 0 {
    return Some(f(0, 0))
  }
  let ptr = @FfmpegRuntime.wasm_alloc_bytes(encoded)
  if ptr == 0 {
    return None
  }
  let rc = f(ptr, encoded.length())
  @FfmpegRuntime.wasm_free(ptr)
  Some(rc)
}

///|
fn pix_fmt_from_name_live(name : String) -> Int32? {
  match
    with_name_bytes(name, fn(ptr, len) {
      js_avutil_call2("mbt_wasm_pix_fmt_from_name", ptr, len)
    }) {
    Some(code) =>
      if code == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
        None
      } else {
        Some(code)
      }
    None => None
  }
}

///|
fn pix_fmt_name_live(code : Int32) -> String {
  if @FfmpegRuntime.is_wasm_ready() {
    js_avutil_call_string1("mbt_wasm_pix_fmt_name", code)
  } else {
    ""
  }
}

///|
fn sample_fmt_from_name_live(name : String) -> Int32? {
  match
    with_name_bytes(name, fn(ptr, len) {
      js_avutil_call2("mbt_wasm_sample_fmt_from_name", ptr, len)
    }) {
    Some(code) =>
      if code == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
        None
      } else {
        Some(code)
      }
    None => None
  }
}

///|
fn sample_fmt_name_live(code : Int32) -> String {
  if @FfmpegRuntime.is_wasm_ready() {
    js_avutil_call_string1("mbt_wasm_sample_fmt_name", code)
  } else {
    ""
  }
}

///|
fn sample_fmt_bytes_live(code : Int32) -> Int32? {
  if @FfmpegRuntime.is_wasm_ready() {
    let n = js_avutil_call1("mbt_wasm_bytes_per_sample", code)
    if n == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
      None
    } else {
      Some(n)
    }
  } else {
    None
  }
}

///|
/// Pure-MoonBit 64-bit rational rescale matching av_rescale_q (AV_ROUND_NEAR_INF).
pub fn rescale_q(
  a : Int64,
  b_num : Int64,
  b_den : Int64,
  c_num : Int64,
  c_den : Int64,
) -> Int64 {
  let num = b_num * c_den
  let den = b_den * c_num
  if den == 0L {
    return 0L
  }
  let mut sign = 1L
  let mut aa = a
  let mut nn = num
  let mut dd = den
  if aa < 0L {
    sign = -sign
    aa = -aa
  }
  if nn < 0L {
    sign = -sign
    nn = -nn
  }
  if dd < 0L {
    sign = -sign
    dd = -dd
  }
  let prod = aa * nn
  let half = dd / 2L
  let q = (prod + half) / dd
  sign * q
}

///|
/// In-memory / Wasm-backed Frame handle on JS matching the native Frame API.
pub struct Frame {
  priv mut closed : Bool
  priv mut width : Int32
  priv mut height : Int32
  priv mut format : Int32
  priv mut nb_samples : Int32
  priv mut sample_rate : Int32
  priv mut writable : Bool
  priv mut planes : Array[Bytes?]
  priv mut linesizes : Array[Int32]
  priv mut pts : Int64
  priv mut pkt_dts : Int64
  priv mut duration : Int64
  priv mut time_base : Rational
  priv mut key_frame : Bool
  priv mut pict_type : Int32
  priv mut color_range : Int32
  priv mut color_primaries : Int32
  priv mut color_trc : Int32
  priv mut colorspace : Int32
  priv mut side_data : Array[(Int32, Bytes)]
  priv mut channels : Int32
  priv mut ch_layout_mask : UInt64
  priv mut wasm_handle : Int32
  priv mut wasm_gen : Int
  priv mut wasm_dirty : Bool
  priv mut js_dirty : Bool
}

///|
pub type AVFrame = Frame

///|
fn empty_planes() -> Array[Bytes?] {
  Array::make(8, None)
}

///|
fn empty_linesizes() -> Array[Int32] {
  Array::make(8, 0)
}

///|
fn empty_time_base() -> Rational {
  Rational::new(0L, 1L)
}

///|
pub fn Frame::new() -> Frame raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(0)
  {
    closed: false,
    width: 0,
    height: 0,
    format: PIX_FMT_NONE,
    nb_samples: 0,
    sample_rate: 0,
    writable: true,
    planes: empty_planes(),
    linesizes: empty_linesizes(),
    pts: AV_NOPTS_VALUE,
    pkt_dts: AV_NOPTS_VALUE,
    duration: 0L,
    time_base: empty_time_base(),
    key_frame: false,
    pict_type: AV_PICTURE_TYPE_NONE,
    color_range: AVCOL_RANGE_UNSPECIFIED,
    color_primaries: 2,
    color_trc: 2,
    colorspace: 2,
    side_data: [],
    channels: 0,
    ch_layout_mask: 0UL,
    wasm_handle: 0,
    wasm_gen: 0,
    wasm_dirty: false,
    js_dirty: false,
  }
}

///|
fn Frame::has_live_wasm(self : Frame) -> Bool {
  if self.wasm_handle <= 0 {
    return false
  }
  let gen = @FfmpegRuntime.wasm_generation()
  if gen == 0 || gen != self.wasm_gen {
    self.wasm_handle = 0
    self.wasm_gen = 0
    self.wasm_dirty = false
    self.js_dirty = false
    return false
  }
  true
}

///|
fn Frame::release_wasm(self : Frame) -> Unit {
  if self.has_live_wasm() {
    wasm_frame_close(self.wasm_handle)
  }
  self.wasm_handle = 0
  self.wasm_gen = 0
  self.wasm_dirty = false
  self.js_dirty = false
}

///|
pub fn Frame::close(self : Frame) -> Unit {
  if !self.closed {
    self.unref()
    self.closed = true
  }
}

///|
pub fn Frame::is_closed(self : Frame) -> Bool {
  self.closed
}

///|
pub fn Frame::unref(self : Frame) -> Unit {
  if self.closed {
    return
  }
  self.release_wasm()
  self.width = 0
  self.height = 0
  self.format = PIX_FMT_NONE
  self.nb_samples = 0
  self.sample_rate = 0
  self.writable = true
  self.planes = empty_planes()
  self.linesizes = empty_linesizes()
  self.pts = AV_NOPTS_VALUE
  self.pkt_dts = AV_NOPTS_VALUE
  self.duration = 0L
  self.time_base = empty_time_base()
  self.key_frame = false
  self.pict_type = AV_PICTURE_TYPE_NONE
  self.color_range = AVCOL_RANGE_UNSPECIFIED
  self.color_primaries = 2
  self.color_trc = 2
  self.colorspace = 2
  self.side_data = []
  self.channels = 0
  self.ch_layout_mask = 0UL
}

///|
fn Frame::alloc_js_planes(
  self : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.width > 0 && self.height > 0 && self.format != PIX_FMT_NONE {
    let w = self.width.to_int()
    let h = self.height.to_int()
    if self.format == PIX_FMT_YUV420P {
      let cw = (w + 1) / 2
      let ch = (h + 1) / 2
      self.planes[0] = Some(Bytes::make(w * h, b'\x00'))
      self.planes[1] = Some(Bytes::make(cw * ch, b'\x00'))
      self.planes[2] = Some(Bytes::make(cw * ch, b'\x00'))
      self.linesizes[0] = self.width
      self.linesizes[1] = cw
      self.linesizes[2] = cw
    } else if self.format == AV_PIX_FMT_YUV422P {
      let cw = (w + 1) / 2
      self.planes[0] = Some(Bytes::make(w * h, b'\x00'))
      self.planes[1] = Some(Bytes::make(cw * h, b'\x00'))
      self.planes[2] = Some(Bytes::make(cw * h, b'\x00'))
      self.linesizes[0] = self.width
      self.linesizes[1] = cw
      self.linesizes[2] = cw
    } else if self.format == AV_PIX_FMT_YUV444P {
      self.planes[0] = Some(Bytes::make(w * h, b'\x00'))
      self.planes[1] = Some(Bytes::make(w * h, b'\x00'))
      self.planes[2] = Some(Bytes::make(w * h, b'\x00'))
      self.linesizes[0] = self.width
      self.linesizes[1] = self.width
      self.linesizes[2] = self.width
    } else if self.format == PIX_FMT_NV12 || self.format == AV_PIX_FMT_NV21 {
      let ch = (h + 1) / 2
      self.planes[0] = Some(Bytes::make(w * h, b'\x00'))
      self.planes[1] = Some(Bytes::make(w * ch, b'\x00'))
      self.linesizes[0] = self.width
      self.linesizes[1] = self.width
    } else if self.format == PIX_FMT_RGB24 || self.format == AV_PIX_FMT_BGR24 {
      self.planes[0] = Some(Bytes::make(w * 3 * h, b'\x00'))
      self.linesizes[0] = self.width * 3
    } else if self.format == AV_PIX_FMT_RGBA ||
      self.format == AV_PIX_FMT_BGRA ||
      self.format == AV_PIX_FMT_ARGB ||
      self.format == AV_PIX_FMT_ABGR {
      self.planes[0] = Some(Bytes::make(w * 4 * h, b'\x00'))
      self.linesizes[0] = self.width * 4
    } else if self.format == PIX_FMT_GRAY8 {
      self.planes[0] = Some(Bytes::make(w * h, b'\x00'))
      self.linesizes[0] = self.width
    } else {
      self.planes[0] = Some(Bytes::make(w * h, b'\x00'))
      self.linesizes[0] = self.width
    }
    self.writable = true
  } else if self.nb_samples > 0 && self.format != PIX_FMT_NONE {
    let ch = if self.channels > 0 { self.channels } else { 1 }
    let bps = SampleFormat::from_int(self.format).bytes_per_sample()
    let per = if bps > 0 { bps } else { 4 }
    let fmt = SampleFormat::from_int(self.format)
    if fmt.is_planar() {
      for c in 0..<ch.to_int() {
        let n = self.nb_samples.to_int() * per.to_int()
        self.planes[c] = Some(Bytes::make(n, b'\x00'))
        self.linesizes[c] = self.nb_samples * per
      }
    } else {
      let n = self.nb_samples.to_int() * per.to_int() * ch.to_int()
      self.planes[0] = Some(Bytes::make(n, b'\x00'))
      self.linesizes[0] = self.nb_samples * per * ch
    }
    self.writable = true
  } else {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
}

///|
pub fn Frame::get_buffer(
  self : Frame,
  _align : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.release_wasm()
  self.alloc_js_planes()
}

///|
fn Frame::wasm_materialize(
  self : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if !self.wasm_dirty || !self.has_live_wasm() {
    return
  }
  let h = self.wasm_handle
  if (self.width > 0 && self.height > 0 && self.format != PIX_FMT_NONE) ||
    self.nb_samples > 0 {
    self.alloc_js_planes()
  }
  wasm_download_frame_planes_raw(h, self)
  for i in 0..<8 {
    match self.planes[i] {
      Some(_) => {
        let ls = js_wasm_call2_opt("mbt_wasm_frame_plane_linesize", h, i)
        if ls > 0 {
          self.linesizes[i] = ls
        }
      }
      None => ()
    }
  }
  self.wasm_dirty = false
}

///|
pub fn Frame::ref_from(
  self : Frame,
  src : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || src.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if src.wasm_dirty {
    src.wasm_materialize()
  }
  self.release_wasm()
  self.width = src.width
  self.height = src.height
  self.format = src.format
  self.nb_samples = src.nb_samples
  self.sample_rate = src.sample_rate
  self.planes = src.planes.copy()
  self.linesizes = src.linesizes.copy()
  self.pts = src.pts
  self.pkt_dts = src.pkt_dts
  self.duration = src.duration
  self.time_base = src.time_base
  self.key_frame = src.key_frame
  self.pict_type = src.pict_type
  self.color_range = src.color_range
  self.color_primaries = src.color_primaries
  self.color_trc = src.color_trc
  self.colorspace = src.colorspace
  self.channels = src.channels
  self.ch_layout_mask = src.ch_layout_mask
  self.writable = false
  src.writable = false
}

///|
pub fn Frame::is_writable(self : Frame) -> Bool {
  if self.closed {
    false
  } else {
    self.writable
  }
}

///|
pub fn Frame::make_writable(
  self : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.wasm_dirty {
    self.wasm_materialize()
  }
  if self.has_live_wasm() {
    self.js_dirty = true
  }
  if !self.writable {
    let next : Array[Bytes?] = Array::make(8, None)
    for i in 0..<8 {
      match self.planes[i] {
        Some(b) => next[i] = Some(js_bytes_clone(b))
        None => next[i] = None
      }
    }
    self.planes = next
    self.writable = true
  }
}

///|
pub fn Frame::width(self : Frame) -> Int32 {
  if self.closed {
    0
  } else {
    self.width
  }
}

///|
pub fn Frame::height(self : Frame) -> Int32 {
  if self.closed {
    0
  } else {
    self.height
  }
}

///|
pub fn Frame::format(self : Frame) -> Int32 {
  if self.closed {
    PIX_FMT_NONE
  } else {
    self.format
  }
}

///|
pub fn Frame::nb_samples(self : Frame) -> Int32 {
  if self.closed {
    0
  } else {
    self.nb_samples
  }
}

///|
pub fn Frame::sample_rate(self : Frame) -> Int32 {
  if self.closed {
    0
  } else {
    self.sample_rate
  }
}

///|
pub fn Frame::set_width(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.width = v
    if self.has_live_wasm() {
      self.js_dirty = true
    }
  }
}

///|
pub fn Frame::set_height(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.height = v
    if self.has_live_wasm() {
      self.js_dirty = true
    }
  }
}

///|
pub fn Frame::set_format(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.format = v
    if self.has_live_wasm() {
      self.js_dirty = true
    }
  }
}

///|
pub fn Frame::set_nb_samples(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.nb_samples = v
    if self.has_live_wasm() {
      self.js_dirty = true
    }
  }
}

///|
pub fn Frame::set_sample_rate(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.sample_rate = v
    if self.has_live_wasm() {
      self.js_dirty = true
    }
  }
}

///|
pub fn Frame::has_plane(self : Frame, index : Int32) -> Bool {
  if self.closed || index < 0 || index >= AV_NUM_DATA_POINTERS {
    return false
  }
  if self.wasm_dirty && self.has_live_wasm() {
    let v = js_wasm_call2_opt_def(
      "mbt_wasm_frame_has_plane",
      self.wasm_handle,
      index,
      -1,
    )
    if v >= 0 {
      return v != 0
    }
    return js_wasm_call2_opt("mbt_wasm_frame_plane_size", self.wasm_handle, index) >
      0
  }
  self.planes[index.to_int()] is Some(_)
}

///|
pub fn Frame::plane_bytes(
  self : Frame,
  index : Int32,
  length : Int32,
) -> Bytes? {
  if self.closed || index < 0 || index >= AV_NUM_DATA_POINTERS || length < 0 {
    return None
  }
  if self.wasm_dirty && self.has_live_wasm() {
    self.wasm_materialize() catch {
      _ => return None
    }
  }
  match self.planes[index.to_int()] {
    Some(buf) => {
      let n = if length.to_int() < buf.length() {
        length.to_int()
      } else {
        buf.length()
      }
      Some(js_bytes_slice(buf, 0, n))
    }
    None => None
  }
}

///|
pub fn Frame::copy_plane_from(
  self : Frame,
  index : Int32,
  src : Bytes,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || index < 0 || index >= AV_NUM_DATA_POINTERS {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.wasm_dirty && self.has_live_wasm() {
    self.wasm_materialize()
  }
  match self.planes[index.to_int()] {
    Some(buf) => {
      if src.length() > buf.length() {
        @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
      }
      self.make_writable()
      match self.planes[index.to_int()] {
        Some(dst_buf) => js_bytes_copy_into(dst_buf, src)
        None => @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
      }
    }
    None => @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
}

///|
pub fn Frame::plane_linesize(self : Frame, index : Int32) -> Int32 {
  if self.closed || index < 0 || index >= AV_NUM_DATA_POINTERS {
    return 0
  }
  if self.wasm_dirty && self.has_live_wasm() {
    let ls = js_wasm_call2_opt(
      "mbt_wasm_frame_plane_linesize",
      self.wasm_handle,
      index,
    )
    if ls != 0 {
      return ls
    }
    self.wasm_materialize() catch {
      _ => return 0
    }
  }
  self.linesizes[index.to_int()]
}

///|
/// Return the exact byte length of plane without allocating a Bytes.
/// Raises FFmpegError(InvalidArg) if the frame is closed, plane is out of
/// range, or the plane has no allocated data buffer.
pub fn Frame::plane_size(
  self : Frame,
  plane : Int,
) -> Int raise @FfmpegRuntime.FFmpegError {
  if self.closed || plane < 0 || plane >= AV_NUM_DATA_POINTERS {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.wasm_dirty && self.has_live_wasm() {
    let n = @FfmpegRuntime.wasm_call2(
      "mbt_wasm_frame_plane_size",
      self.wasm_handle,
      plane,
    )
    if n <= 0 {
      @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
    }
    return n
  }
  match self.planes[plane] {
    Some(buf) => buf.length()
    None => {
      @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
      0
    }
  }
}

///|
/// Copy plane bytes directly into caller-provided dst with bounds checking,
/// returning the number of bytes written (zero heap allocation).
/// When the frame is Wasm-resident, reads straight from Wasm linear memory
/// without materializing JS plane buffers.
pub fn Frame::read_plane_into(
  self : Frame,
  plane : Int,
  dst : FixedArray[Byte],
) -> Int raise @FfmpegRuntime.FFmpegError {
  if self.closed || plane < 0 || plane >= AV_NUM_DATA_POINTERS {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.wasm_dirty && self.has_live_wasm() {
    let n = @FfmpegRuntime.wasm_call2(
      "mbt_wasm_frame_plane_size",
      self.wasm_handle,
      plane,
    )
    if n <= 0 || dst.length() < n {
      @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
    }
    let ptr = @FfmpegRuntime.wasm_scratch_alloc(n)
    if ptr == 0 {
      @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
    }
    let copied = @FfmpegRuntime.wasm_call4(
      "mbt_wasm_frame_copy_plane_to",
      self.wasm_handle,
      plane,
      ptr,
      n,
    )
    if copied < 0 {
      @FfmpegRuntime.wasm_scratch_release(ptr)
      @FfmpegRuntime.check(copied)
    }
    let take = if copied > 0 { copied } else { n }
    @FfmpegRuntime.wasm_read_bytes_into_fixed(ptr, take, dst)
    @FfmpegRuntime.wasm_scratch_release(ptr)
    return take
  }
  match self.planes[plane] {
    None => {
      @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
      0
    }
    Some(buf) => {
      let n = buf.length()
      if dst.length() < n {
        @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
      }
      js_bytes_copy_into_fixed(dst, buf)
      n
    }
  }
}

///|
/// String -> String metadata dictionary matching native AVDictionary semantics.
pub struct Dictionary {
  priv mut closed : Bool
  priv entries : Map[String, String]
}

///|
pub fn Dictionary::new() -> Dictionary {
  { closed: false, entries: Map([]), }
}

///|
pub fn Dictionary::close(self : Dictionary) -> Unit {
  self.entries.clear()
  self.closed = true
}

///|
pub fn Dictionary::set(
  self : Dictionary,
  key : String,
  value : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if key.contains("\u{0}") || value.contains("\u{0}") {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.closed {
    self.closed = false
  }
  self.entries[key] = value
}

///|
pub fn Dictionary::get(self : Dictionary, key : String) -> String? {
  if self.closed {
    None
  } else {
    self.entries.get(key)
  }
}

///|
pub fn Dictionary::count(self : Dictionary) -> Int32 {
  if self.closed {
    0
  } else {
    self.entries.length()
  }
}

///|
pub fn Dictionary::remove(
  self : Dictionary,
  key : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if key.contains("\u{0}") {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !self.closed {
    self.entries.remove(key)
  }
}

///|
pub fn Dictionary::entries(self : Dictionary) -> Array[(String, String)] {
  if self.closed {
    []
  } else {
    self.entries.to_array()
  }
}

///|
pub fn Frame::pts(self : Frame) -> Int64 {
  if self.closed {
    0L
  } else {
    self.pts
  }
}

///|
pub fn Frame::set_pts(self : Frame, v : Int64) -> Unit {
  if !self.closed {
    self.pts = v
  }
}

///|
pub fn Frame::pkt_dts(self : Frame) -> Int64 {
  if self.closed {
    0L
  } else {
    self.pkt_dts
  }
}

///|
pub fn Frame::set_pkt_dts(self : Frame, v : Int64) -> Unit {
  if !self.closed {
    self.pkt_dts = v
  }
}

///|
pub fn Frame::duration(self : Frame) -> Int64 {
  if self.closed {
    0L
  } else {
    self.duration
  }
}

///|
pub fn Frame::set_duration(self : Frame, v : Int64) -> Unit {
  if !self.closed {
    self.duration = v
  }
}

///|
pub fn Frame::time_base(self : Frame) -> Rational {
  if self.closed {
    Rational::new(0L, 0L)
  } else {
    self.time_base
  }
}

///|
pub fn Frame::set_time_base(self : Frame, tb : Rational) -> Unit {
  if !self.closed {
    self.time_base = tb
  }
}

///|
pub fn Frame::key_frame(self : Frame) -> Bool {
  if self.closed {
    false
  } else {
    self.key_frame
  }
}

///|
pub fn Frame::set_key_frame(self : Frame, v : Bool) -> Unit {
  if !self.closed {
    self.key_frame = v
  }
}

///|
pub fn Frame::pict_type(self : Frame) -> Int32 {
  if self.closed {
    0
  } else {
    self.pict_type
  }
}

///|
pub fn Frame::set_pict_type(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.pict_type = v
  }
}

///|
pub fn Frame::color_range(self : Frame) -> Int32 {
  if self.closed {
    0
  } else {
    self.color_range
  }
}

///|
pub fn Frame::set_color_range(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.color_range = v
  }
}

///|
pub fn Frame::color_primaries(self : Frame) -> Int32 {
  if self.closed {
    0
  } else {
    self.color_primaries
  }
}

///|
pub fn Frame::set_color_primaries(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.color_primaries = v
  }
}

///|
pub fn Frame::color_trc(self : Frame) -> Int32 {
  if self.closed {
    0
  } else {
    self.color_trc
  }
}

///|
pub fn Frame::set_color_trc(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.color_trc = v
  }
}

///|
pub fn Frame::colorspace(self : Frame) -> Int32 {
  if self.closed {
    0
  } else {
    self.colorspace
  }
}

///|
pub fn Frame::set_colorspace(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.colorspace = v
  }
}

///|
pub fn Frame::channels(self : Frame) -> Int32 {
  if self.closed {
    0
  } else {
    self.channels
  }
}

///|
pub fn Frame::set_channels(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.channels = v
    self.ch_layout_mask = ChannelLayout::default_for(v).to_mask()
    if self.has_live_wasm() {
      self.js_dirty = true
    }
  }
}

///|
pub fn Frame::ch_layout_describe(self : Frame) -> String {
  if self.closed {
    ""
  } else {
    ChannelLayout::from_mask(self.ch_layout_mask).describe()
  }
}

///|
fn copy_plane_array(src : Array[Bytes?]) -> Array[Bytes?] {
  let next : Array[Bytes?] = Array::make(8, None)
  for i in 0..<8 {
    match src[i] {
      Some(b) => next[i] = Some(js_bytes_clone(b))
      None => next[i] = None
    }
  }
  next
}

///|
pub fn Frame::clone(self : Frame) -> Frame raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.wasm_dirty {
    self.wasm_materialize()
  }
  {
    closed: false,
    width: self.width,
    height: self.height,
    format: self.format,
    nb_samples: self.nb_samples,
    sample_rate: self.sample_rate,
    writable: true,
    planes: copy_plane_array(self.planes),
    linesizes: self.linesizes.copy(),
    pts: self.pts,
    pkt_dts: self.pkt_dts,
    duration: self.duration,
    time_base: self.time_base,
    key_frame: self.key_frame,
    pict_type: self.pict_type,
    color_range: self.color_range,
    color_primaries: self.color_primaries,
    color_trc: self.color_trc,
    colorspace: self.colorspace,
    side_data: self.side_data.copy(),
    channels: self.channels,
    ch_layout_mask: self.ch_layout_mask,
    wasm_handle: 0,
    wasm_gen: 0,
    wasm_dirty: false,
    js_dirty: false,
  }
}

///|
pub fn Frame::copy_props(
  self : Frame,
  src : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || src.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.pts = src.pts
  self.pkt_dts = src.pkt_dts
  self.duration = src.duration
  self.time_base = src.time_base
  self.key_frame = src.key_frame
  self.pict_type = src.pict_type
  self.color_range = src.color_range
  self.color_primaries = src.color_primaries
  self.color_trc = src.color_trc
  self.colorspace = src.colorspace
  self.sample_rate = src.sample_rate
}

///|
priv struct LogState {
  mut level : Int32
}

///|
let js_log_state : LogState = { level: AV_LOG_INFO, }

///|
fn log_get_level() -> Int32 {
  js_log_state.level
}

///|
fn log_set_level(level : Int32) -> Unit {
  js_log_state.level = level
}

///|
/// In-memory audio FIFO matching native `AVAudioFifo` (sample-based ring).
pub struct AudioFifo {
  priv mut closed : Bool
  priv sample_fmt : Int32
  priv channels : Int32
  priv mut capacity : Int32
  priv mut stored : Int32
  priv mut planes : Array[Bytes]
}

///|
fn fifo_plane_count(fmt : Int32, channels : Int32) -> Int32 {
  if SampleFormat::from_int(fmt).is_planar() {
    channels
  } else {
    1
  }
}

///|
fn fifo_bps(fmt : Int32) -> Int32 {
  let n = SampleFormat::from_int(fmt).bytes_per_sample()
  if n > 0 {
    n
  } else {
    0
  }
}

///|
fn fifo_empty_planes(n : Int32) -> Array[Bytes] {
  let out : Array[Bytes] = []
  for i in 0..<n.to_int() {
    ignore(i)
    out.push(Bytes::make(0, b'\x00'))
  }
  out
}

///|
fn bytes_concat(a : Bytes, b : Bytes) -> Bytes {
  js_bytes_concat(a, b)
}

///|
fn bytes_slice(src : Bytes, start : Int32, len : Int32) -> Bytes {
  js_bytes_slice(src, start.to_int(), (start + len).to_int())
}

///|
pub fn AudioFifo::new(
  sample_fmt : Int32,
  channels : Int32,
  nb_samples : Int32,
) -> AudioFifo raise @FfmpegRuntime.FFmpegError {
  if channels <= 0 || nb_samples < 0 || fifo_bps(sample_fmt) == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  {
    closed: false,
    sample_fmt,
    channels,
    capacity: nb_samples,
    stored: 0,
    planes: fifo_empty_planes(fifo_plane_count(sample_fmt, channels)),
  }
}

///|
pub fn AudioFifo::close(self : AudioFifo) -> Unit {
  if !self.closed {
    self.stored = 0
    self.capacity = 0
    self.planes = []
    self.closed = true
  }
}

///|
pub fn AudioFifo::size(self : AudioFifo) -> Int32 {
  if self.closed {
    0
  } else {
    self.stored
  }
}

///|
pub fn AudioFifo::space(self : AudioFifo) -> Int32 {
  if self.closed {
    0
  } else {
    self.capacity - self.stored
  }
}

///|
pub fn AudioFifo::realloc(
  self : AudioFifo,
  nb_samples : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || nb_samples < self.stored {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.capacity = nb_samples
}

///|
fn fifo_grow(fifo : AudioFifo, needed : Int32) -> Unit {
  if needed > fifo.capacity {
    fifo.capacity = needed
  }
}

///|
pub fn AudioFifo::write_bytes(
  self : AudioFifo,
  data : Bytes,
  nb_samples : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || nb_samples < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if nb_samples == 0 {
    return
  }
  let need = sample_buffer_size(self.sample_fmt, self.channels, nb_samples)
  if data.length() < need.to_int() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  fifo_grow(self, self.stored + nb_samples)
  let planar = SampleFormat::from_int(self.sample_fmt).is_planar()
  if planar {
    let plane_n = (nb_samples * fifo_bps(self.sample_fmt)).to_int()
    for c in 0..<self.channels.to_int() {
      let start = c * plane_n
      let chunk = bytes_slice(data, start, plane_n)
      self.planes[c] = bytes_concat(self.planes[c], chunk)
    }
  } else {
    let n = need.to_int()
    self.planes[0] = bytes_concat(self.planes[0], bytes_slice(data, 0, n))
  }
  self.stored = self.stored + nb_samples
}

///|
fn fifo_take(
  fifo : AudioFifo,
  nb_samples : Int32,
  consume : Bool,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  if fifo.closed || nb_samples < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let n = if nb_samples > fifo.stored { fifo.stored } else { nb_samples }
  if n == 0 {
    return Bytes::make(0, b'\x00')
  }
  let planar = SampleFormat::from_int(fifo.sample_fmt).is_planar()
  let bps = fifo_bps(fifo.sample_fmt)
  if planar {
    let plane_n = (n * bps).to_int()
    let total = plane_n * fifo.channels.to_int()
    let out = Bytes::makei(total, fn(i) {
      let c = i / plane_n
      let off = i % plane_n
      fifo.planes[c][off]
    })
    if consume {
      for c in 0..<fifo.channels.to_int() {
        let rest = fifo.planes[c].length() - plane_n
        fifo.planes[c] = bytes_slice(fifo.planes[c], plane_n, rest)
      }
      fifo.stored = fifo.stored - n
    }
    out
  } else {
    let nbytes = (n * bps * fifo.channels).to_int()
    let out = bytes_slice(fifo.planes[0], 0, nbytes)
    if consume {
      let rest = fifo.planes[0].length() - nbytes
      fifo.planes[0] = bytes_slice(fifo.planes[0], nbytes, rest)
      fifo.stored = fifo.stored - n
    }
    out
  }
}

///|
pub fn AudioFifo::read_bytes(
  self : AudioFifo,
  nb_samples : Int32,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  fifo_take(self, nb_samples, true)
}

///|
pub fn AudioFifo::peek_bytes(
  self : AudioFifo,
  nb_samples : Int32,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  fifo_take(self, nb_samples, false)
}

///|
pub fn AudioFifo::drain(
  self : AudioFifo,
  nb_samples : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || nb_samples < 0 || nb_samples > self.stored {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let _ = fifo_take(self, nb_samples, true)
}

///|
pub fn AudioFifo::reset(self : AudioFifo) -> Unit {
  if !self.closed {
    self.stored = 0
    self.planes = fifo_empty_planes(
      fifo_plane_count(self.sample_fmt, self.channels),
    )
  }
}

///|
pub struct HwDeviceContext {
  priv mut closed : Bool
  priv mut handle : Int32
}

///|
pub fn hwdevice_find_type_by_name(name : String) -> Int32 {
  match
    with_name_bytes(name, fn(ptr, len) {
      js_avutil_call2("mbt_wasm_hwdevice_find_type_by_name", ptr, len)
    }) {
    Some(code) =>
      if code == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
        HWDEVICE_TYPE_NONE
      } else {
        code
      }
    None => HWDEVICE_TYPE_NONE
  }
}

///|
pub fn hwdevice_get_type_name(device_type : Int32) -> String {
  if @FfmpegRuntime.is_wasm_ready() {
    js_avutil_call_string1("mbt_wasm_hwdevice_get_type_name", device_type)
  } else {
    ""
  }
}

///|
pub fn hwdevice_iterate_types(prev : Int32) -> Int32 {
  if @FfmpegRuntime.is_wasm_ready() {
    let next = js_avutil_call1("mbt_wasm_hwdevice_iterate_types", prev)
    if next == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
      HWDEVICE_TYPE_NONE
    } else {
      next
    }
  } else {
    HWDEVICE_TYPE_NONE
  }
}

///|
pub fn HwDeviceContext::create(
  device_type : Int32,
  device~ : String = "",
) -> HwDeviceContext raise @FfmpegRuntime.FFmpegError {
  if !@FfmpegRuntime.is_wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized(
      "AvUtil::HwDeviceContext::create",
    )
  }
  if device_type <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let encoded = @utf8.encode(device)
  let ptr = if encoded.length() == 0 {
    0
  } else {
    @FfmpegRuntime.wasm_alloc_bytes(encoded)
  }
  if encoded.length() > 0 && ptr == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  let rc = js_avutil_call3(
    "mbt_wasm_hwdevice_create",
    device_type,
    ptr,
    encoded.length(),
  )
  if ptr != 0 {
    @FfmpegRuntime.wasm_free(ptr)
  }
  if rc <= 0 {
    let code = if rc < 0 { rc } else { @FfmpegRuntime.averror_enomem() }
    @FfmpegRuntime.check(code)
  }
  { closed: false, handle: rc, }
}

///|
pub fn HwDeviceContext::close(self : HwDeviceContext) -> Unit {
  if self.closed {
    return
  }
  if self.handle > 0 && @FfmpegRuntime.is_wasm_ready() {
    ignore(js_avutil_call1("mbt_wasm_hwdevice_close", self.handle))
  }
  self.handle = 0
  self.closed = true
}

///|
extern "js" fn js_bytes_slice(b : Bytes, start : Int, end_ : Int) -> Bytes =
  #| (b, s, e) => b.slice(s, e)

///|
extern "js" fn js_bytes_clone(b : Bytes) -> Bytes =
  #| (b) => b.slice()

///|
extern "js" fn js_bytes_copy_into(dst : Bytes, src : Bytes) -> Unit =
  #| (dst, src) => { dst.set(src, 0); }

///|
extern "js" fn js_bytes_copy_into_fixed(
  dst : FixedArray[Byte],
  src : Bytes,
) -> Unit =
  #| (dst, src) => { dst.set(src, 0); }

///|
extern "js" fn js_bytes_concat(a : Bytes, b : Bytes) -> Bytes =
  #| (a, b) => {
  #|   const out = new Uint8Array(a.length + b.length);
  #|   out.set(a, 0);
  #|   out.set(b, a.length);
  #|   return out;
  #| }

///|
extern "js" fn js_wasm_call1_opt(name : String, a0 : Int32) -> Int32 =
  #| (name, a0) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return 0;
  #|   try {
  #|     if (typeof b.call1 === "function") return b.call1(name, a0 | 0) | 0;
  #|     if (typeof b.call === "function") return b.call(name, a0 | 0) | 0;
  #|   } catch (_) {}
  #|   return 0;
  #| }

///|
extern "js" fn js_wasm_call2_opt(name : String, a0 : Int32, a1 : Int32) -> Int32 =
  #| (name, a0, a1) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return 0;
  #|   try {
  #|     if (typeof b.call2 === "function") return b.call2(name, a0 | 0, a1 | 0) | 0;
  #|     if (typeof b.call === "function") return b.call(name, a0 | 0, a1 | 0) | 0;
  #|   } catch (_) {}
  #|   return 0;
  #| }

///|
extern "js" fn js_wasm_call2_opt_def(
  name : String,
  a0 : Int32,
  a1 : Int32,
  def : Int32,
) -> Int32 =
  #| (name, a0, a1, def) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return def | 0;
  #|   try {
  #|     if (typeof b.call2 === "function") return b.call2(name, a0 | 0, a1 | 0) | 0;
  #|     if (typeof b.call === "function") return b.call(name, a0 | 0, a1 | 0) | 0;
  #|   } catch (_) {}
  #|   return def | 0;
  #| }

///|
pub fn wasm_frame_close(handle : Int32) -> Unit {
  if handle > 0 {
    ignore(@FfmpegRuntime.wasm_call1("mbt_wasm_frame_close", handle))
  }
}

///|
/// Allocate a Wasm AVFrame handle matching frame's metadata and buffers,
/// without copying plane payload bytes (used for output frames like SwScale dst).
pub fn wasm_prepare_frame_shell(
  frame : Frame,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  if frame.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let h = @FfmpegRuntime.wasm_call0("mbt_wasm_frame_new")
  if h <= 0 {
    if h < 0 {
      @FfmpegRuntime.check(h)
    }
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  if frame.width > 0 {
    let rc = @FfmpegRuntime.wasm_call2("mbt_wasm_frame_set_width", h, frame.width)
    if rc < 0 {
      wasm_frame_close(h)
      @FfmpegRuntime.check(rc)
    }
  }
  if frame.height > 0 {
    let rc = @FfmpegRuntime.wasm_call2("mbt_wasm_frame_set_height", h, frame.height)
    if rc < 0 {
      wasm_frame_close(h)
      @FfmpegRuntime.check(rc)
    }
  }
  let frc = @FfmpegRuntime.wasm_call2("mbt_wasm_frame_set_format", h, frame.format)
  if frc < 0 {
    wasm_frame_close(h)
    @FfmpegRuntime.check(frc)
  }
  if frame.nb_samples > 0 {
    let nrc = @FfmpegRuntime.wasm_call2("mbt_wasm_frame_set_nb_samples", h, frame.nb_samples)
    if nrc < 0 {
      wasm_frame_close(h)
      @FfmpegRuntime.check(nrc)
    }
  }
  if frame.sample_rate > 0 {
    let rrc = @FfmpegRuntime.wasm_call2("mbt_wasm_frame_set_sample_rate", h, frame.sample_rate)
    if rrc < 0 {
      wasm_frame_close(h)
      @FfmpegRuntime.check(rrc)
    }
  }
  if frame.channels > 0 {
    ignore(js_wasm_call2_opt("mbt_wasm_frame_set_channels", h, frame.channels))
  }
  if (frame.width > 0 && frame.height > 0 && frame.format != PIX_FMT_NONE) ||
    frame.nb_samples > 0 {
    let brc = @FfmpegRuntime.wasm_call2("mbt_wasm_frame_get_buffer", h, 0)
    if brc < 0 {
      wasm_frame_close(h)
      @FfmpegRuntime.check(brc)
    }
  }
  h
}

///|
/// Upload a JS Frame (metadata + plane payloads) into a fresh Wasm AVFrame slot
/// using the bridge's reusable scratch buffer (zero per-plane malloc/free).
pub fn wasm_upload_frame(
  frame : Frame,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  let h = wasm_prepare_frame_shell(frame)
  for i in 0..<8 {
    match frame.planes[i] {
      Some(buf) =>
        if buf.length() > 0 {
          let ptr = @FfmpegRuntime.wasm_scratch_write(buf)
          if ptr == 0 {
            wasm_frame_close(h)
            @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
          }
          let rc = @FfmpegRuntime.wasm_call4(
            "mbt_wasm_frame_copy_plane_from",
            h,
            i,
            ptr,
            buf.length(),
          )
          @FfmpegRuntime.wasm_scratch_release(ptr)
          if rc < 0 {
            wasm_frame_close(h)
            @FfmpegRuntime.check(rc)
          }
        }
      None => ()
    }
  }
  h
}

///|
fn wasm_download_frame_planes_raw(
  handle : Int32,
  dst : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  for i in 0..<8 {
    match dst.planes[i] {
      None => ()
      Some(dst_buf) => {
        let want = dst_buf.length()
        if want <= 0 {
          continue
        }
        let raw_n = @FfmpegRuntime.wasm_call2("mbt_wasm_frame_plane_size", handle, i)
        if raw_n <= 0 {
          continue
        }
        let n = if raw_n < want { raw_n } else { want }
        let ptr = @FfmpegRuntime.wasm_scratch_alloc(n)
        if ptr == 0 {
          @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
        }
        let copied = @FfmpegRuntime.wasm_call4(
          "mbt_wasm_frame_copy_plane_to",
          handle,
          i,
          ptr,
          n,
        )
        if copied < 0 {
          @FfmpegRuntime.wasm_scratch_release(ptr)
          @FfmpegRuntime.check(copied)
        }
        let take = if copied > 0 { copied } else { n }
        @FfmpegRuntime.wasm_read_bytes_into(ptr, take, dst_buf)
        @FfmpegRuntime.wasm_scratch_release(ptr)
      }
    }
  }
}

///|
/// Download metadata + plane payloads from a Wasm AVFrame slot into dst.
pub fn wasm_download_frame_into(
  handle : Int32,
  dst : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if dst.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let w = js_wasm_call1_opt("mbt_wasm_frame_width", handle)
  let ht = js_wasm_call1_opt("mbt_wasm_frame_height", handle)
  let fmt = @FfmpegRuntime.wasm_call1("mbt_wasm_frame_format", handle)
  let ns = @FfmpegRuntime.wasm_call1("mbt_wasm_frame_nb_samples", handle)
  let sr = @FfmpegRuntime.wasm_call1("mbt_wasm_frame_sample_rate", handle)
  let ch = js_wasm_call1_opt("mbt_wasm_frame_channels", handle)
  dst.set_width(w)
  dst.set_height(ht)
  dst.set_format(fmt)
  dst.set_nb_samples(ns)
  dst.set_sample_rate(sr)
  if ch > 0 {
    dst.set_channels(ch)
  }
  if (w > 0 && ht > 0 && fmt != PIX_FMT_NONE) || ns > 0 {
    dst.get_buffer(0)
  }
  wasm_download_frame_planes_into(handle, dst)
}

///|
/// Download only plane payloads from a Wasm AVFrame slot into an already-buffered
/// JS Frame using the bridge's reusable scratch buffer (zero JS allocs per plane).
pub fn wasm_download_frame_planes_into(
  handle : Int32,
  dst : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if dst.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  dst.make_writable()
  wasm_download_frame_planes_raw(handle, dst)
}

///|
/// Download a Wasm AVFrame slot into a fresh JS Frame and close the slot.
pub fn wasm_download_frame(
  handle : Int32,
) -> Frame raise @FfmpegRuntime.FFmpegError {
  let frame = Frame::new()
  errdefer wasm_frame_close(handle)
  wasm_download_frame_into(handle, frame)
  wasm_frame_close(handle)
  frame
}

///|
/// Borrow a live Wasm AVFrame handle for frame without closing it on return.
/// If frame already has a clean resident Wasm handle, returns it immediately
/// with zero copies and zero slot allocations. Otherwise uploads frame once
/// and attaches the handle to frame (released on frame.close()/unref()).
pub fn wasm_borrow_frame(
  frame : Frame,
) -> (Int32, Bool) raise @FfmpegRuntime.FFmpegError {
  if frame.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if frame.has_live_wasm() {
    if !frame.js_dirty {
      return (frame.wasm_handle, false)
    }
    if frame.wasm_dirty {
      frame.wasm_materialize()
    }
    frame.release_wasm()
    let h = wasm_upload_frame(frame)
    frame.wasm_handle = h
    frame.wasm_gen = @FfmpegRuntime.wasm_generation()
    frame.wasm_dirty = false
    frame.js_dirty = false
    return (h, false)
  }
  (wasm_upload_frame(frame), true)
}

///|
/// Acquire a Wasm AVFrame handle suitable as a destination frame (e.g. SwScale
/// dst). Reuses dst resident handle if clean; otherwise allocates a shell
/// (returned with fresh = true). Pair with wasm_mark_dst_written on success
/// or wasm_frame_close on failure when fresh is true.
pub fn wasm_acquire_dst_frame(
  dst : Frame,
) -> (Int32, Bool) raise @FfmpegRuntime.FFmpegError {
  if dst.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if dst.has_live_wasm() && !dst.js_dirty {
    return (dst.wasm_handle, false)
  }
  let h = wasm_prepare_frame_shell(dst)
  (h, true)
}

///|
/// Mark dst as owning handle after a Wasm stage wrote into handle.
/// Marks planes as wasm_dirty so downstream Wasm stages consume handle
/// directly with zero plane downloads.
pub fn wasm_mark_dst_written(dst : Frame, handle : Int32) -> Unit {
  if dst.wasm_handle != handle {
    dst.release_wasm()
  }
  dst.wasm_handle = handle
  dst.wasm_gen = @FfmpegRuntime.wasm_generation()
  dst.wasm_dirty = true
  dst.js_dirty = false
  dst.planes = empty_planes()
  dst.linesizes = empty_linesizes()
}

///|
/// Attach an existing Wasm AVFrame slot to dst with metadata synced and
/// planes kept lazily in Wasm (wasm_dirty = true, zero plane byte downloads).
pub fn wasm_adopt_frame_into(
  handle : Int32,
  dst : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if dst.closed {
    wasm_frame_close(handle)
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let w = js_wasm_call1_opt("mbt_wasm_frame_width", handle)
  let ht = js_wasm_call1_opt("mbt_wasm_frame_height", handle)
  let fmt = @FfmpegRuntime.wasm_call1("mbt_wasm_frame_format", handle)
  let ns = @FfmpegRuntime.wasm_call1("mbt_wasm_frame_nb_samples", handle)
  let sr = @FfmpegRuntime.wasm_call1("mbt_wasm_frame_sample_rate", handle)
  let ch = js_wasm_call1_opt("mbt_wasm_frame_channels", handle)
  if dst.wasm_handle != handle {
    dst.release_wasm()
  }
  dst.width = w
  dst.height = ht
  dst.format = fmt
  dst.nb_samples = ns
  dst.sample_rate = sr
  if ch > 0 {
    dst.channels = ch
  }
  dst.wasm_handle = handle
  dst.wasm_gen = @FfmpegRuntime.wasm_generation()
  dst.wasm_dirty = true
  dst.js_dirty = false
  dst.planes = empty_planes()
  dst.linesizes = empty_linesizes()
}

///|
/// Wrap a Wasm AVFrame slot in a fresh JS Frame without downloading plane bytes.
/// The handle stays resident until frame.close() / frame.unref().
pub fn wasm_adopt_frame(
  handle : Int32,
) -> Frame raise @FfmpegRuntime.FFmpegError {
  let frame = Frame::new()
  errdefer wasm_frame_close(handle)
  wasm_adopt_frame_into(handle, frame)
  frame
}

///|
///|
extern "js" fn js_avutil_call4(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2, a3) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.call) return -38;
  #|   return b.call(name, a0, a1, a2, a3) | 0;
  #| }

extern "js" fn js_avutil_call6(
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
pub struct HwFramesContext {
  priv mut closed : Bool
  priv mut handle : Int32
}

///|
pub fn wasm_hwdevice_handle(dev : HwDeviceContext) -> Int32 {
  if dev.closed {
    0
  } else {
    dev.handle
  }
}

///|
pub fn wasm_hwframes_handle(frames : HwFramesContext) -> Int32 {
  if frames.closed {
    0
  } else {
    frames.handle
  }
}

///|
pub fn wasm_adopt_hwframes(handle : Int32) -> HwFramesContext {
  { closed: handle <= 0, handle }
}

///|
pub fn HwFramesContext::create(
  dev : HwDeviceContext,
  format : Int32,
  sw_format : Int32,
  width : Int32,
  height : Int32,
  initial_pool_size~ : Int32 = 0,
) -> HwFramesContext raise @FfmpegRuntime.FFmpegError {
  if !@FfmpegRuntime.is_wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized(
      "AvUtil::HwFramesContext::create",
    )
  }
  if dev.closed || dev.handle <= 0 || format < 0 || sw_format < 0 || width <= 0 ||
    height <= 0 || initial_pool_size < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let rc = js_avutil_call6(
    "mbt_wasm_hwframes_create",
    dev.handle,
    format,
    sw_format,
    width,
    height,
    initial_pool_size,
  )
  if rc <= 0 {
    let code = if rc < 0 { rc } else { @FfmpegRuntime.averror_enomem() }
    @FfmpegRuntime.check(code)
  }
  { closed: false, handle: rc }
}

///|
pub fn HwFramesContext::get_buffer(
  self : HwFramesContext,
  frame : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || self.handle <= 0 || frame.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !@FfmpegRuntime.is_wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized(
      "AvUtil::HwFramesContext::get_buffer",
    )
  }
  let (fh, fresh) = wasm_acquire_dst_frame(frame)
  let rc = js_avutil_call2("mbt_wasm_hwframes_get_buffer", self.handle, fh)
  if rc < 0 {
    if fresh {
      wasm_frame_close(fh)
    }
    @FfmpegRuntime.check(rc)
  }
  wasm_adopt_frame_into(fh, frame)
}

///|
pub fn HwFramesContext::format(self : HwFramesContext) -> Int32 {
  if self.closed || self.handle <= 0 || !@FfmpegRuntime.is_wasm_ready() {
    PIX_FMT_NONE
  } else {
    js_avutil_call1("mbt_wasm_hwframes_format", self.handle)
  }
}

///|
pub fn HwFramesContext::sw_format(self : HwFramesContext) -> Int32 {
  if self.closed || self.handle <= 0 || !@FfmpegRuntime.is_wasm_ready() {
    PIX_FMT_NONE
  } else {
    js_avutil_call1("mbt_wasm_hwframes_sw_format", self.handle)
  }
}

///|
pub fn HwFramesContext::width(self : HwFramesContext) -> Int32 {
  if self.closed || self.handle <= 0 || !@FfmpegRuntime.is_wasm_ready() {
    0
  } else {
    js_avutil_call1("mbt_wasm_hwframes_width", self.handle)
  }
}

///|
pub fn HwFramesContext::height(self : HwFramesContext) -> Int32 {
  if self.closed || self.handle <= 0 || !@FfmpegRuntime.is_wasm_ready() {
    0
  } else {
    js_avutil_call1("mbt_wasm_hwframes_height", self.handle)
  }
}

///|
pub fn HwFramesContext::close(self : HwFramesContext) -> Unit {
  if self.closed {
    return
  }
  if self.handle > 0 && @FfmpegRuntime.is_wasm_ready() {
    ignore(js_avutil_call1("mbt_wasm_hwframes_close", self.handle))
  }
  self.handle = 0
  self.closed = true
}

///|
pub fn Frame::hw_transfer_data(
  dst : Frame,
  src : Frame,
  flags~ : Int32 = 0,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if dst.closed || src.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !@FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enosys())
  }
  let (src_h, src_fresh) = wasm_borrow_frame(src)
  let (dst_h, dst_fresh) = wasm_acquire_dst_frame(dst)
  let rc = js_avutil_call3("mbt_wasm_frame_hw_transfer_data", dst_h, src_h, flags)
  if src_fresh {
    wasm_frame_close(src_h)
  }
  if rc < 0 {
    if dst_fresh {
      wasm_frame_close(dst_h)
    }
    @FfmpegRuntime.check(rc)
  }
  wasm_adopt_frame_into(dst_h, dst)
}

///|
pub fn Frame::is_hw_frame(self : Frame) -> Bool {
  if self.closed {
    return false
  }
  if self.has_live_wasm() && @FfmpegRuntime.is_wasm_ready() {
    js_avutil_call1("mbt_wasm_frame_is_hw_frame", self.wasm_handle) != 0
  } else {
    false
  }
}

///|
pub fn Frame::side_data_types(self : Frame) -> Array[Int32] {
  if self.closed {
    return []
  }
  if self.has_live_wasm() && @FfmpegRuntime.is_wasm_ready() {
    let n = js_avutil_call1("mbt_wasm_frame_side_data_count", self.wasm_handle)
    let out : Array[Int32] = []
    for i = 0; i < n; i = i + 1 {
      let t = js_avutil_call2("mbt_wasm_frame_side_data_type_at", self.wasm_handle, i)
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
pub fn Frame::side_data(self : Frame, data_type : Int32) -> Bytes? {
  if self.closed {
    return None
  }
  if self.has_live_wasm() && @FfmpegRuntime.is_wasm_ready() {
    let rc = js_avutil_call2("mbt_wasm_frame_side_data_get", self.wasm_handle, data_type)
    if rc <= 0 {
      return None
    }
    let ptr = js_avutil_call0("mbt_wasm_last_blob_ptr")
    let len = js_avutil_call0("mbt_wasm_last_blob_len")
    let out = if ptr != 0 && len > 0 {
      @FfmpegRuntime.wasm_read_bytes(ptr, len)
    } else {
      b""
    }
    ignore(js_avutil_call0("mbt_wasm_last_blob_free"))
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
pub fn Frame::add_side_data(
  self : Frame,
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
    let rc = js_avutil_call4("mbt_wasm_frame_add_side_data", self.wasm_handle, data_type, ptr, data.length())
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
  next.push((data_type, js_bytes_clone(data)))
  self.side_data = next
}
