///|
// port-status: accepted
//
// libavutil (opraying/ffmpeg/AvUtil) — foundation layer (native + js).
//
// Shared pure-MoonBit types and constants (Rational, time bases, pixel
// formats, sample formats, channel layouts, log levels, hardware-device
// type listing) live here; backend-specific Frame, Dictionary, AudioFifo,
// HwDeviceContext, and libavutil C/Wasm calls live in avutil_native.mbt
// and avutil_js.mbt.

///|
/// `LIBAVUTIL_VERSION_INT` of the linked (or Wasm) libavutil.
pub fn version() -> UInt32 {
  avutil_version()
}

///|
/// Major version component of LIBAVUTIL_VERSION_INT.
pub fn version_major() -> UInt32 {
  let v = avutil_version()
  (v >> 16) & 0xFFU
}

///|
/// Minor version component of LIBAVUTIL_VERSION_INT.
pub fn version_minor() -> UInt32 {
  let v = avutil_version()
  (v >> 8) & 0xFFU
}

///|
/// Micro version component of LIBAVUTIL_VERSION_INT.
pub fn version_micro() -> UInt32 {
  let v = avutil_version()
  v & 0xFFU
}

///|
/// configuration() decoded as a MoonBit String.
pub fn configuration_string() -> String {
  @utf8.decode_lossy(configuration())
}

///|
/// license() decoded as a MoonBit String.
pub fn license_string() -> String {
  @utf8.decode_lossy(license())
}

///|
/// AV_TIME_BASE_Q numerator (1).
pub const AV_TIME_BASE_Q_NUM : Int64 = 1L

///|
/// AV_TIME_BASE_Q denominator (1000000).
pub const AV_TIME_BASE_Q_DEN : Int64 = 1_000_000L

///|
/// AV_NOPTS_VALUE: sentinel timestamp (INT64_MIN).
pub const AV_NOPTS_VALUE : Int64 = -9223372036854775808L

///|
/// error_message passthrough (`av_strerror` / `mbt_wasm_strerror` when
/// the Wasm bridge is live; otherwise FfmpegRuntime).
pub fn error_message(code : Int32) -> String {
  let live = avutil_strerror_live(code)
  if !live.is_empty() {
    live
  } else {
    @FfmpegRuntime.error_message(code)
  }
}

///|
/// Rescale a microsecond timestamp (AV_TIME_BASE units) into
/// num/den units — the most common av_rescale_q call shape.
pub fn rescale_from_microseconds(ts : Int64, num : Int64, den : Int64) -> Int64 {
  rescale_q(ts, AV_TIME_BASE_Q_NUM, AV_TIME_BASE_Q_DEN, num, den)
}

///|
/// AV_PIX_FMT_NONE (-1): no pixel format set — the frame default.
pub const PIX_FMT_NONE : Int32 = -1

///|
/// AV_PIX_FMT_YUV420P (0).
pub const PIX_FMT_YUV420P : Int32 = 0

///|
/// AV_PIX_FMT_RGB24 (2): packed RGB, 24bpp.
pub const PIX_FMT_RGB24 : Int32 = 2

///|
/// AV_PIX_FMT_GRAY8 (8).
pub const PIX_FMT_GRAY8 : Int32 = 8

///|
/// AV_PIX_FMT_NV12 (23).
pub const PIX_FMT_NV12 : Int32 = 23

///|
/// `AV_CH_LAYOUT_MONO` (`AV_CH_FRONT_CENTER`).
pub const AV_CH_LAYOUT_MONO : UInt64 = 4UL

///|
/// `AV_CH_LAYOUT_STEREO` (`FL|FR`).
pub const AV_CH_LAYOUT_STEREO : UInt64 = 3UL

///|
/// `AV_CH_LAYOUT_2POINT1` (`stereo|LFE`).
pub const AV_CH_LAYOUT_2POINT1 : UInt64 = 11UL

///|
/// `AV_CH_LAYOUT_SURROUND` (`stereo|FC`).
pub const AV_CH_LAYOUT_SURROUND : UInt64 = 7UL

///|
/// `AV_CH_LAYOUT_5POINT0` (`surround|SL|SR`).
pub const AV_CH_LAYOUT_5POINT0 : UInt64 = 0x607UL

///|
/// `AV_CH_LAYOUT_5POINT1` (`5.0|LFE`).
pub const AV_CH_LAYOUT_5POINT1 : UInt64 = 0x60FUL

///|
/// `AV_CH_LAYOUT_7POINT1` (`5.1|BL|BR`).
pub const AV_CH_LAYOUT_7POINT1 : UInt64 = 0x63FUL

///|
/// A rational number num/den, mirroring libavutil's AVRational.
#derive(Eq, Debug)
pub struct Rational {
  num : Int64
  den : Int64
}

///|
pub extend Rational with Eq::{equal, not_equal}

///|
/// Build a Rational from numerator/denominator (not normalized).
pub fn Rational::new(num : Int64, den : Int64) -> Rational {
  { num, den, }
}

///|
/// Integer `n` as the rational `n/1`.
pub fn Rational::from_int(n : Int64) -> Rational {
  { num: n, den: 1L, }
}

///|
/// The rational 0/1.
pub fn Rational::zero() -> Rational {
  { num: 0L, den: 1L, }
}

///|
/// AV_TIME_BASE_Q as a Rational (1/1000000).
pub fn time_base_q() -> Rational {
  { num: AV_TIME_BASE_Q_NUM, den: AV_TIME_BASE_Q_DEN, }
}

///|
/// Whether this rational is a usable libav time base (den != 0).
pub fn Rational::is_valid(self : Rational) -> Bool {
  self.den != 0L
}

///|
/// `av_q2d`: convert to Double (`num/den`). 0.0 when den is 0.
pub fn Rational::to_double(self : Rational) -> Double {
  if self.den == 0L {
    0.0
  } else {
    self.num.to_double() / self.den.to_double()
  }
}

///|
/// Alias of `to_double` (`av_q2d`).
pub fn Rational::q2d(self : Rational) -> Double {
  self.to_double()
}

///|
/// `av_inv_q`: swap numerator and denominator.
pub fn Rational::inv(self : Rational) -> Rational {
  { num: self.den, den: self.num, }
}

///|
fn gcd64(a : Int64, b : Int64) -> Int64 {
  let mut x = a
  let mut y = b
  while y != 0L {
    let t = x % y
    x = y
    y = t
  }
  if x < 0L {
    -x
  } else {
    x
  }
}

///|
/// `av_reduce`: gcd-normalize. Sign is kept on the numerator; den >= 0
/// except for 0/0 which is left unchanged.
pub fn Rational::reduce(self : Rational) -> Rational {
  if self.num == 0L && self.den == 0L {
    return self
  }
  if self.num == 0L {
    return { num: 0L, den: 1L, }
  }
  let g = gcd64(self.num, self.den)
  if g == 0L {
    return self
  }
  let mut n = self.num / g
  let mut d = self.den / g
  if d < 0L {
    n = -n
    d = -d
  }
  { num: n, den: d, }
}

///|
/// `av_add_q`.
pub fn Rational::add(self : Rational, other : Rational) -> Rational {
  let n = self.num * other.den + other.num * self.den
  let d = self.den * other.den
  Rational::new(n, d).reduce()
}

///|
/// `av_sub_q`.
pub fn Rational::sub(self : Rational, other : Rational) -> Rational {
  self.add(Rational::new(-other.num, other.den))
}

///|
/// `av_mul_q`.
pub fn Rational::mul(self : Rational, other : Rational) -> Rational {
  Rational::new(self.num * other.num, self.den * other.den).reduce()
}

///|
/// `av_div_q`.
pub fn Rational::div(self : Rational, other : Rational) -> Rational {
  self.mul(other.inv())
}

///|
/// `av_cmp_q`: -1 / 0 / 1, or `Int32::min` when the comparison is
/// undefined (0/0).
pub fn Rational::cmp(self : Rational, other : Rational) -> Int32 {
  let tmp = self.num * other.den - other.num * self.den
  if tmp != 0L {
    let mut adj = tmp
    if self.den < 0L {
      adj = -adj
    }
    if other.den < 0L {
      adj = -adj
    }
    if adj < 0L {
      -1
    } else {
      1
    }
  } else if self.den != 0L && other.den != 0L {
    0
  } else if self.num != 0L && other.num != 0L {
    let sa = if self.num < 0L { -1 } else { 1 }
    let sb = if other.num < 0L { -1 } else { 1 }
    sa - sb
  } else {
    -2147483648
  }
}

///|
/// av_rescale_q(a, self, other): rescale a from this time base to
/// other's time base.
pub fn Rational::rescale(self : Rational, a : Int64, other : Rational) -> Int64 {
  rescale_q(a, self.num, self.den, other.num, other.den)
}

///|
/// `av_rescale_q(a, bq, cq)` — Rational-shaped sibling of the 5-arg
/// `rescale_q` (MoonBit does not overload the existing Int64 form).
pub fn rescale_q_rational(a : Int64, bq : Rational, cq : Rational) -> Int64 {
  bq.rescale(a, cq)
}

///|
fn rescale_rnd_abs(
  prod : Int64,
  den : Int64,
  mode : Int32,
  negative : Bool,
) -> Int64 {
  if den == 0L {
    return 0L
  }
  let q = prod / den
  let rem = prod % den
  if rem == 0L {
    return q
  }
  let bump = if mode == AV_ROUND_ZERO {
    false
  } else if mode == AV_ROUND_INF {
    true
  } else if mode == AV_ROUND_DOWN {
    negative
  } else if mode == AV_ROUND_UP {
    !negative
  } else {
    // AV_ROUND_NEAR_INF: nearest, halfway away from zero.
    rem * 2L >= den
  }
  if bump {
    q + 1L
  } else {
    q
  }
}

///|
/// Pure `av_rescale_q_rnd(a, bq, cq, rnd)` matching libavutil rounding
/// (`AV_ROUND_*`, optionally OR'd with `AV_ROUND_PASS_MINMAX`).
pub fn rescale_q_rnd(
  a : Int64,
  bq : Rational,
  cq : Rational,
  rnd : Int32,
) -> Int64 {
  let pass = (rnd & AV_ROUND_PASS_MINMAX) != 0
  if pass {
    if a == AV_NOPTS_VALUE || a == 9223372036854775807L {
      return a
    }
  }
  let mode = rnd & 7
  let num = bq.num * cq.den
  let den = bq.den * cq.num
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
  let mag = rescale_rnd_abs(prod, dd, mode, sign < 0L)
  sign * mag
}

///|
/// Current libav log level (`av_log_get_level`).
pub fn get_level() -> Int32 {
  log_get_level()
}

///|
/// Set the libav log level (`av_log_set_level`).
pub fn set_level(level : Int32) -> Unit {
  log_set_level(level)
}

///|
/// A pixel format (`AVPixelFormat`) as an Int32 newtype.
#derive(Eq, Debug)
pub struct PixelFormat {
  code : Int32
}

///|
pub extend PixelFormat with Eq::{equal, not_equal}

///|
pub fn PixelFormat::from_int(code : Int32) -> PixelFormat {
  { code, }
}

///|
pub fn PixelFormat::to_int(self : PixelFormat) -> Int32 {
  self.code
}

///|
fn pix_fmt_name_of(code : Int32) -> String {
  if code == AV_PIX_FMT_NONE {
    "none"
  } else if code == AV_PIX_FMT_YUV420P {
    "yuv420p"
  } else if code == AV_PIX_FMT_YUYV422 {
    "yuyv422"
  } else if code == AV_PIX_FMT_RGB24 {
    "rgb24"
  } else if code == AV_PIX_FMT_BGR24 {
    "bgr24"
  } else if code == AV_PIX_FMT_YUV422P {
    "yuv422p"
  } else if code == AV_PIX_FMT_YUV444P {
    "yuv444p"
  } else if code == AV_PIX_FMT_GRAY8 {
    "gray"
  } else if code == AV_PIX_FMT_NV12 {
    "nv12"
  } else if code == AV_PIX_FMT_NV21 {
    "nv21"
  } else if code == AV_PIX_FMT_ARGB {
    "argb"
  } else if code == AV_PIX_FMT_RGBA {
    "rgba"
  } else if code == AV_PIX_FMT_ABGR {
    "abgr"
  } else if code == AV_PIX_FMT_BGRA {
    "bgra"
  } else {
    ""
  }
}

///|
/// `av_get_pix_fmt`: look up a pixel format by (lowercase) name.
pub fn PixelFormat::from_name(name : String) -> PixelFormat? {
  match pix_fmt_from_name_live(name) {
    Some(code) =>
      if code == AV_PIX_FMT_NONE {
        if name == "none" {
          Some(PixelFormat::from_int(AV_PIX_FMT_NONE))
        } else {
          None
        }
      } else {
        Some(PixelFormat::from_int(code))
      }
    None => pix_fmt_from_name_table(name)
  }
}

///|
fn pix_fmt_from_name_table(name : String) -> PixelFormat? {
  if name == "none" {
    Some(PixelFormat::from_int(AV_PIX_FMT_NONE))
  } else if name == "yuv420p" {
    Some(PixelFormat::from_int(AV_PIX_FMT_YUV420P))
  } else if name == "yuyv422" {
    Some(PixelFormat::from_int(AV_PIX_FMT_YUYV422))
  } else if name == "rgb24" {
    Some(PixelFormat::from_int(AV_PIX_FMT_RGB24))
  } else if name == "bgr24" {
    Some(PixelFormat::from_int(AV_PIX_FMT_BGR24))
  } else if name == "yuv422p" {
    Some(PixelFormat::from_int(AV_PIX_FMT_YUV422P))
  } else if name == "yuv444p" {
    Some(PixelFormat::from_int(AV_PIX_FMT_YUV444P))
  } else if name == "gray" || name == "gray8" {
    Some(PixelFormat::from_int(AV_PIX_FMT_GRAY8))
  } else if name == "nv12" {
    Some(PixelFormat::from_int(AV_PIX_FMT_NV12))
  } else if name == "nv21" {
    Some(PixelFormat::from_int(AV_PIX_FMT_NV21))
  } else if name == "argb" {
    Some(PixelFormat::from_int(AV_PIX_FMT_ARGB))
  } else if name == "rgba" {
    Some(PixelFormat::from_int(AV_PIX_FMT_RGBA))
  } else if name == "abgr" {
    Some(PixelFormat::from_int(AV_PIX_FMT_ABGR))
  } else if name == "bgra" {
    Some(PixelFormat::from_int(AV_PIX_FMT_BGRA))
  } else {
    None
  }
}

///|
/// `av_get_pix_fmt_name`. Empty string when unknown.
pub fn PixelFormat::name(self : PixelFormat) -> String {
  let live = pix_fmt_name_live(self.code)
  if !live.is_empty() {
    live
  } else {
    pix_fmt_name_of(self.code)
  }
}

///|
/// Number of color components (`AVPixFmtDescriptor.nb_components`).
pub fn PixelFormat::nb_components(self : PixelFormat) -> Int32 {
  if self.code == AV_PIX_FMT_NONE {
    0
  } else if self.code == AV_PIX_FMT_GRAY8 {
    1
  } else if self.code == AV_PIX_FMT_RGBA ||
    self.code == AV_PIX_FMT_BGRA ||
    self.code == AV_PIX_FMT_ARGB ||
    self.code == AV_PIX_FMT_ABGR {
    4
  } else {
    3
  }
}

///|
/// Average bits per pixel (`av_get_bits_per_pixel`).
pub fn PixelFormat::bits_per_pixel(self : PixelFormat) -> Int32 {
  if self.code == AV_PIX_FMT_YUV420P ||
    self.code == AV_PIX_FMT_NV12 ||
    self.code == AV_PIX_FMT_NV21 {
    12
  } else if self.code == AV_PIX_FMT_YUYV422 || self.code == AV_PIX_FMT_YUV422P {
    16
  } else if self.code == AV_PIX_FMT_RGB24 ||
    self.code == AV_PIX_FMT_BGR24 ||
    self.code == AV_PIX_FMT_YUV444P {
    24
  } else if self.code == AV_PIX_FMT_RGBA ||
    self.code == AV_PIX_FMT_BGRA ||
    self.code == AV_PIX_FMT_ARGB ||
    self.code == AV_PIX_FMT_ABGR {
    32
  } else if self.code == AV_PIX_FMT_GRAY8 {
    8
  } else {
    0
  }
}

///|
/// Whether this is an RGB-family format (`AV_PIX_FMT_FLAG_RGB`).
pub fn PixelFormat::is_rgb(self : PixelFormat) -> Bool {
  self.code == AV_PIX_FMT_RGB24 ||
  self.code == AV_PIX_FMT_BGR24 ||
  self.code == AV_PIX_FMT_RGBA ||
  self.code == AV_PIX_FMT_BGRA ||
  self.code == AV_PIX_FMT_ARGB ||
  self.code == AV_PIX_FMT_ABGR
}

///|
/// Whether this format has an alpha channel (`AV_PIX_FMT_FLAG_ALPHA`).
pub fn PixelFormat::has_alpha(self : PixelFormat) -> Bool {
  self.code == AV_PIX_FMT_RGBA ||
  self.code == AV_PIX_FMT_BGRA ||
  self.code == AV_PIX_FMT_ARGB ||
  self.code == AV_PIX_FMT_ABGR
}

///|
/// Whether this is a planar format (`AV_PIX_FMT_FLAG_PLANAR`).
pub fn PixelFormat::is_planar(self : PixelFormat) -> Bool {
  self.code == AV_PIX_FMT_YUV420P ||
  self.code == AV_PIX_FMT_YUV422P ||
  self.code == AV_PIX_FMT_YUV444P ||
  self.code == AV_PIX_FMT_NV12 ||
  self.code == AV_PIX_FMT_NV21
}

///|
/// An audio sample format (`AVSampleFormat`) as an Int32 newtype.
#derive(Eq, Debug)
pub struct SampleFormat {
  code : Int32
}

///|
pub extend SampleFormat with Eq::{equal, not_equal}

///|
pub fn SampleFormat::from_int(code : Int32) -> SampleFormat {
  { code, }
}

///|
pub fn SampleFormat::to_int(self : SampleFormat) -> Int32 {
  self.code
}

///|
/// `av_get_sample_fmt`: look up a sample format by name.
pub fn SampleFormat::from_name(name : String) -> SampleFormat? {
  match sample_fmt_from_name_live(name) {
    Some(code) =>
      if code == AV_SAMPLE_FMT_NONE {
        if name == "none" {
          Some(SampleFormat::from_int(AV_SAMPLE_FMT_NONE))
        } else {
          None
        }
      } else {
        Some(SampleFormat::from_int(code))
      }
    None => sample_fmt_from_name_table(name)
  }
}

///|
fn sample_fmt_from_name_table(name : String) -> SampleFormat? {
  if name == "u8" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_U8))
  } else if name == "s16" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_S16))
  } else if name == "s32" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_S32))
  } else if name == "flt" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_FLT))
  } else if name == "dbl" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_DBL))
  } else if name == "u8p" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_U8P))
  } else if name == "s16p" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_S16P))
  } else if name == "s32p" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_S32P))
  } else if name == "fltp" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_FLTP))
  } else if name == "dblp" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_DBLP))
  } else if name == "s64" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_S64))
  } else if name == "s64p" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_S64P))
  } else if name == "none" {
    Some(SampleFormat::from_int(AV_SAMPLE_FMT_NONE))
  } else {
    None
  }
}

///|
/// `av_get_sample_fmt_name`. Empty string when unknown.
pub fn SampleFormat::name(self : SampleFormat) -> String {
  let live = sample_fmt_name_live(self.code)
  if !live.is_empty() {
    return live
  }
  sample_fmt_name_of(self.code)
}

///|
fn sample_fmt_name_of(code : Int32) -> String {
  if code == AV_SAMPLE_FMT_U8 {
    "u8"
  } else if code == AV_SAMPLE_FMT_S16 {
    "s16"
  } else if code == AV_SAMPLE_FMT_S32 {
    "s32"
  } else if code == AV_SAMPLE_FMT_FLT {
    "flt"
  } else if code == AV_SAMPLE_FMT_DBL {
    "dbl"
  } else if code == AV_SAMPLE_FMT_U8P {
    "u8p"
  } else if code == AV_SAMPLE_FMT_S16P {
    "s16p"
  } else if code == AV_SAMPLE_FMT_S32P {
    "s32p"
  } else if code == AV_SAMPLE_FMT_FLTP {
    "fltp"
  } else if code == AV_SAMPLE_FMT_DBLP {
    "dblp"
  } else if code == AV_SAMPLE_FMT_S64 {
    "s64"
  } else if code == AV_SAMPLE_FMT_S64P {
    "s64p"
  } else if code == AV_SAMPLE_FMT_NONE {
    "none"
  } else {
    ""
  }
}

///|
/// `av_get_bytes_per_sample`.
pub fn SampleFormat::bytes_per_sample(self : SampleFormat) -> Int32 {
  match sample_fmt_bytes_live(self.code) {
    Some(n) => return n
    None => ()
  }
  if self.code == AV_SAMPLE_FMT_U8 || self.code == AV_SAMPLE_FMT_U8P {
    1
  } else if self.code == AV_SAMPLE_FMT_S16 || self.code == AV_SAMPLE_FMT_S16P {
    2
  } else if self.code == AV_SAMPLE_FMT_S32 ||
    self.code == AV_SAMPLE_FMT_S32P ||
    self.code == AV_SAMPLE_FMT_FLT ||
    self.code == AV_SAMPLE_FMT_FLTP {
    4
  } else if self.code == AV_SAMPLE_FMT_DBL ||
    self.code == AV_SAMPLE_FMT_DBLP ||
    self.code == AV_SAMPLE_FMT_S64 ||
    self.code == AV_SAMPLE_FMT_S64P {
    8
  } else {
    0
  }
}

///|
/// `av_sample_fmt_is_planar`.
pub fn SampleFormat::is_planar(self : SampleFormat) -> Bool {
  self.code == AV_SAMPLE_FMT_U8P ||
  self.code == AV_SAMPLE_FMT_S16P ||
  self.code == AV_SAMPLE_FMT_S32P ||
  self.code == AV_SAMPLE_FMT_FLTP ||
  self.code == AV_SAMPLE_FMT_DBLP ||
  self.code == AV_SAMPLE_FMT_S64P
}

///|
/// `av_get_packed_sample_fmt`.
pub fn SampleFormat::get_packed(self : SampleFormat) -> SampleFormat {
  if self.code == AV_SAMPLE_FMT_U8P {
    SampleFormat::from_int(AV_SAMPLE_FMT_U8)
  } else if self.code == AV_SAMPLE_FMT_S16P {
    SampleFormat::from_int(AV_SAMPLE_FMT_S16)
  } else if self.code == AV_SAMPLE_FMT_S32P {
    SampleFormat::from_int(AV_SAMPLE_FMT_S32)
  } else if self.code == AV_SAMPLE_FMT_FLTP {
    SampleFormat::from_int(AV_SAMPLE_FMT_FLT)
  } else if self.code == AV_SAMPLE_FMT_DBLP {
    SampleFormat::from_int(AV_SAMPLE_FMT_DBL)
  } else if self.code == AV_SAMPLE_FMT_S64P {
    SampleFormat::from_int(AV_SAMPLE_FMT_S64)
  } else {
    self
  }
}

///|
/// `av_get_planar_sample_fmt`.
pub fn SampleFormat::get_planar(self : SampleFormat) -> SampleFormat {
  if self.code == AV_SAMPLE_FMT_U8 {
    SampleFormat::from_int(AV_SAMPLE_FMT_U8P)
  } else if self.code == AV_SAMPLE_FMT_S16 {
    SampleFormat::from_int(AV_SAMPLE_FMT_S16P)
  } else if self.code == AV_SAMPLE_FMT_S32 {
    SampleFormat::from_int(AV_SAMPLE_FMT_S32P)
  } else if self.code == AV_SAMPLE_FMT_FLT {
    SampleFormat::from_int(AV_SAMPLE_FMT_FLTP)
  } else if self.code == AV_SAMPLE_FMT_DBL {
    SampleFormat::from_int(AV_SAMPLE_FMT_DBLP)
  } else if self.code == AV_SAMPLE_FMT_S64 {
    SampleFormat::from_int(AV_SAMPLE_FMT_S64P)
  } else {
    self
  }
}

///|
/// Media type (`AVMediaType`) as an Int32 newtype.
#derive(Eq, Debug)
pub struct MediaType {
  code : Int32
}

///|
pub extend MediaType with Eq::{equal, not_equal}

///|
pub fn MediaType::from_int(code : Int32) -> MediaType {
  { code, }
}

///|
pub fn MediaType::to_int(self : MediaType) -> Int32 {
  self.code
}

///|
pub fn MediaType::unknown() -> MediaType {
  MediaType::from_int(AVMEDIA_TYPE_UNKNOWN)
}

///|
pub fn MediaType::video() -> MediaType {
  MediaType::from_int(AVMEDIA_TYPE_VIDEO)
}

///|
pub fn MediaType::audio() -> MediaType {
  MediaType::from_int(AVMEDIA_TYPE_AUDIO)
}

///|
pub fn MediaType::data() -> MediaType {
  MediaType::from_int(AVMEDIA_TYPE_DATA)
}

///|
pub fn MediaType::subtitle() -> MediaType {
  MediaType::from_int(AVMEDIA_TYPE_SUBTITLE)
}

///|
pub fn MediaType::attachment() -> MediaType {
  MediaType::from_int(AVMEDIA_TYPE_ATTACHMENT)
}

///|
/// `av_get_media_type_string`. `"unknown"` when the type is not recognised.
pub fn media_type_string(media_type : Int32) -> String {
  if media_type == AVMEDIA_TYPE_VIDEO {
    "video"
  } else if media_type == AVMEDIA_TYPE_AUDIO {
    "audio"
  } else if media_type == AVMEDIA_TYPE_DATA {
    "data"
  } else if media_type == AVMEDIA_TYPE_SUBTITLE {
    "subtitle"
  } else if media_type == AVMEDIA_TYPE_ATTACHMENT {
    "attachment"
  } else {
    "unknown"
  }
}

///|
pub fn MediaType::name(self : MediaType) -> String {
  media_type_string(self.code)
}

///|
/// Channel layout as a native-order bitmask (`AV_CH_LAYOUT_*`).
#derive(Eq, Debug)
pub struct ChannelLayout {
  mask : UInt64
}

///|
pub extend ChannelLayout with Eq::{equal, not_equal}

///|
pub fn ChannelLayout::from_mask(mask : UInt64) -> ChannelLayout {
  { mask, }
}

///|
pub fn ChannelLayout::to_mask(self : ChannelLayout) -> UInt64 {
  self.mask
}

///|
pub fn ChannelLayout::mono() -> ChannelLayout {
  ChannelLayout::from_mask(AV_CH_LAYOUT_MONO)
}

///|
pub fn ChannelLayout::stereo() -> ChannelLayout {
  ChannelLayout::from_mask(AV_CH_LAYOUT_STEREO)
}

///|
pub fn ChannelLayout::layout_5point1() -> ChannelLayout {
  ChannelLayout::from_mask(AV_CH_LAYOUT_5POINT1)
}

///|
pub fn ChannelLayout::layout_7point1() -> ChannelLayout {
  ChannelLayout::from_mask(AV_CH_LAYOUT_7POINT1)
}

///|
/// `av_channel_layout_default` for the common 1–8 channel counts.
pub fn ChannelLayout::default_for(nb_channels : Int32) -> ChannelLayout {
  if nb_channels == 1 {
    ChannelLayout::mono()
  } else if nb_channels == 2 {
    ChannelLayout::stereo()
  } else if nb_channels == 3 {
    ChannelLayout::from_mask(AV_CH_LAYOUT_SURROUND)
  } else if nb_channels == 6 {
    ChannelLayout::layout_5point1()
  } else if nb_channels == 8 {
    ChannelLayout::layout_7point1()
  } else if nb_channels == 5 {
    ChannelLayout::from_mask(AV_CH_LAYOUT_5POINT0)
  } else {
    ChannelLayout::from_mask(0UL)
  }
}

///|
fn u64_popcount(mask : UInt64) -> Int32 {
  let mut n = 0
  let mut v = mask
  while v != 0UL {
    n = n + 1
    v = v & (v - 1UL)
  }
  n
}

///|
/// Number of channels in this layout (popcount of the mask).
pub fn ChannelLayout::nb_channels(self : ChannelLayout) -> Int32 {
  u64_popcount(self.mask)
}

///|
/// Human-readable description matching `av_channel_layout_describe`
/// for the common layouts (mono/stereo/5.1/7.1/…).
pub fn ChannelLayout::describe(self : ChannelLayout) -> String {
  if self.mask == AV_CH_LAYOUT_MONO {
    "mono"
  } else if self.mask == AV_CH_LAYOUT_STEREO {
    "stereo"
  } else if self.mask == AV_CH_LAYOUT_2POINT1 {
    "2.1"
  } else if self.mask == AV_CH_LAYOUT_SURROUND {
    "3.0"
  } else if self.mask == AV_CH_LAYOUT_5POINT0 {
    "5.0"
  } else if self.mask == AV_CH_LAYOUT_5POINT1 {
    "5.1"
  } else if self.mask == AV_CH_LAYOUT_7POINT1 {
    "7.1"
  } else if self.mask == 0UL {
    "unknown"
  } else {
    let n = self.nb_channels()
    "\{n} channels"
  }
}

///|
/// Stride of plane `plane` — alias of `plane_linesize`.
pub fn Frame::linesize(self : Frame, plane : Int32) -> Int32 {
  self.plane_linesize(plane)
}

///|
/// Whether this frame is a key frame — alias of `key_frame`.
pub fn Frame::is_key_frame(self : Frame) -> Bool {
  self.key_frame()
}

///|
/// Whether the dictionary has no entries.
pub fn Dictionary::is_empty(self : Dictionary) -> Bool {
  self.count() == 0
}

///|
/// Keys of every entry, in iteration order.
pub fn Dictionary::keys(self : Dictionary) -> Array[String] {
  let ks : Array[String] = []
  for e in self.entries() {
    ks.push(e.0)
  }
  ks
}

///|
/// Deep copy of this dictionary (`av_dict_copy`).
pub fn Dictionary::copy(
  self : Dictionary,
) -> Dictionary raise @FfmpegRuntime.FFmpegError {
  let out = Dictionary::new()
  for e in self.entries() {
    out.set(e.0, e.1)
  }
  out
}

///|
fn split_by_sep_chars(s : String, seps : String) -> Array[String] {
  let parts : Array[String] = []
  let mut cur = ""
  for c in s {
    if seps.contains_char(c) {
      if !cur.is_empty() {
        parts.push(cur)
        cur = ""
      }
    } else {
      cur = "\{cur}\{c}"
    }
  }
  if !cur.is_empty() {
    parts.push(cur)
  }
  parts
}

///|
fn split_once_sep_chars(s : String, seps : String) -> (String, String)? {
  let mut key = ""
  let chars = s.to_array()
  let mut i = 0
  while i < chars.length() {
    if seps.contains_char(chars[i]) {
      let mut val = ""
      i = i + 1
      while i < chars.length() {
        val = "\{val}\{chars[i]}"
        i = i + 1
      }
      return Some((key, val))
    }
    key = "\{key}\{chars[i]}"
    i = i + 1
  }
  None
}

///|
/// `av_dict_parse_string`: parse `str` using `key_val_sep` / `pairs_sep`
/// as *sets* of separator characters, inserting into this dictionary.
pub fn Dictionary::parse_string(
  self : Dictionary,
  str : String,
  key_val_sep : String,
  pairs_sep : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if key_val_sep.is_empty() || pairs_sep.is_empty() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if str.is_empty() {
    return
  }
  let pairs = split_by_sep_chars(str, pairs_sep)
  for pair in pairs {
    match split_once_sep_chars(pair, key_val_sep) {
      Some((k, v)) => {
        if k.is_empty() {
          @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
        }
        self.set(k, v)
      }
      None => @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
    }
  }
}

///|
/// Packed/planar sample bytes needed for `nb_samples` of `fmt`/`channels`
/// (`av_samples_get_buffer_size` with align=1).
pub fn sample_buffer_size(
  fmt : Int32,
  channels : Int32,
  nb_samples : Int32,
) -> Int32 {
  let bps = SampleFormat::from_int(fmt).bytes_per_sample()
  bps * channels * nb_samples
}

///|
/// Registered hardware-device types (`av_hwdevice_iterate_types`).
/// Empty when the backend has no libavutil (JS without Wasm).
pub fn list_hw_device_types() -> Array[Int32] {
  let out : Array[Int32] = []
  let mut prev = HWDEVICE_TYPE_NONE
  while true {
    let next = hwdevice_iterate_types(prev)
    if next == HWDEVICE_TYPE_NONE {
      break
    }
    out.push(next)
    prev = next
  }
  out
}
