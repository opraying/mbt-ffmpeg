///|
// JS/Wasm backend for opraying/ffmpeg/AvUtil.
//
// Pure types (Rational, rescale_q, Dictionary) and in-memory Frame buffers
// work directly on JS; when globalThis.__mbt_ffmpeg_wasm is initialized,
// version/configuration queries delegate to the Wasm libavutil exports.

///|
fn avutil_version() -> UInt32 {
  if @FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.wasm_call0("mbt_wasm_avutil_version").reinterpret_as_uint()
  } else {
    0U
  }
}

///|
/// FFmpeg configure string (from Wasm libavutil when initialized, else a
/// descriptive placeholder).
pub fn configuration() -> Bytes {
  if @FfmpegRuntime.is_wasm_ready() {
    let s = @FfmpegRuntime.wasm_call_string0("mbt_wasm_avutil_configuration")
    if !s.is_empty() {
      return @utf8.encode(s)
    }
  }
  @utf8.encode("js-wasm (uninitialized)")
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
  }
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
  self.width = 0
  self.height = 0
  self.format = PIX_FMT_NONE
  self.nb_samples = 0
  self.sample_rate = 0
  self.writable = true
  self.planes = empty_planes()
  self.linesizes = empty_linesizes()
}

///|
pub fn Frame::get_buffer(
  self : Frame,
  _align : Int32,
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
    } else if self.format == PIX_FMT_NV12 {
      let ch = (h + 1) / 2
      self.planes[0] = Some(Bytes::make(w * h, b'\x00'))
      self.planes[1] = Some(Bytes::make(w * ch, b'\x00'))
      self.linesizes[0] = self.width
      self.linesizes[1] = self.width
    } else if self.format == PIX_FMT_RGB24 {
      self.planes[0] = Some(Bytes::make(w * 3 * h, b'\x00'))
      self.linesizes[0] = self.width * 3
    } else {
      self.planes[0] = Some(Bytes::make(w * h, b'\x00'))
      self.linesizes[0] = self.width
    }
    self.writable = true
  } else if self.nb_samples > 0 && self.format != PIX_FMT_NONE {
    let n = self.nb_samples.to_int() * 4
    self.planes[0] = Some(Bytes::make(n, b'\x00'))
    self.linesizes[0] = n
    self.writable = true
  } else {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
}

///|
pub fn Frame::ref_from(
  self : Frame,
  src : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed || src.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  self.width = src.width
  self.height = src.height
  self.format = src.format
  self.nb_samples = src.nb_samples
  self.sample_rate = src.sample_rate
  self.planes = src.planes.copy()
  self.linesizes = src.linesizes.copy()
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
  if !self.writable {
    let next : Array[Bytes?] = Array::make(8, None)
    for i in 0..<8 {
      match self.planes[i] {
        Some(b) => next[i] = Some(Bytes::from_iter(b.iter()))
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
  }
}

///|
pub fn Frame::set_height(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.height = v
  }
}

///|
pub fn Frame::set_format(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.format = v
  }
}

///|
pub fn Frame::set_nb_samples(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.nb_samples = v
  }
}

///|
pub fn Frame::set_sample_rate(self : Frame, v : Int32) -> Unit {
  if !self.closed {
    self.sample_rate = v
  }
}

///|
pub fn Frame::has_plane(self : Frame, index : Int32) -> Bool {
  if self.closed || index < 0 || index >= AV_NUM_DATA_POINTERS {
    return false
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
  match self.planes[index.to_int()] {
    Some(buf) => {
      let n = if length.to_int() < buf.length() {
        length.to_int()
      } else {
        buf.length()
      }
      Some(Bytes::makei(n, fn(i) { buf[i] }))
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
  match self.planes[index.to_int()] {
    Some(buf) => {
      if src.length() > buf.length() {
        @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
      }
      self.make_writable()
      let updated = Bytes::makei(buf.length(), fn(i) {
        if i < src.length() {
          src[i]
        } else {
          buf[i]
        }
      })
      self.planes[index.to_int()] = Some(updated)
    }
    None => @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
}

///|
pub fn Frame::plane_linesize(self : Frame, index : Int32) -> Int32 {
  if self.closed || index < 0 || index >= AV_NUM_DATA_POINTERS {
    return 0
  }
  self.linesizes[index.to_int()]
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
