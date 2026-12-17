///|
// port-status: accepted
//
// libavutil (`opraying/ffmpeg/AvUtil`) — foundation layer.
//
// Day-one slice: version/configuration queries, the `av_rescale_q` inline
// shim, and core constants. Full-port milestone adds, for the decode path:
// the owning `Frame` handle (`AVFrame*`, Class-A finalizer
// `av_frame_free`), the `Rational` value type, and the string->string
// `Dictionary` handle (`av_dict_*`). The rest of the generated facade
// (AVBuffer, image utilities, ...) lands in later milestones; see
// docs/PORTING.md and docs/ARCHITECTURE.md for the ownership model.

///|
/// `LIBAVUTIL_VERSION_INT` of the linked libavutil.
extern "C" fn avutil_version() -> UInt32 = "avutil_version"

///|
/// `avutil_configuration()` (libav-owned string, copied out in C).
extern "C" fn mbt_avutil_configuration_bytes() -> Bytes = "mbt_avutil_configuration_bytes"

///|
/// `av_rescale_q(a, {b_num,b_den}, {c_num,c_den})`; `av_rescale_q` is a
/// `static inline` in rational.h, hence the glue shim.
extern "C" fn mbt_avutil_rescale_q(
  a : Int64,
  b_num : Int64,
  b_den : Int64,
  c_num : Int64,
  c_den : Int64,
) -> Int64 = "mbt_avutil_rescale_q"

///|
/// Major version component of `LIBAVUTIL_VERSION_INT`.
pub fn version_major() -> UInt32 {
  let v = avutil_version()
  (v >> 16) & 0xFFU
}

///|
/// Minor version component of `LIBAVUTIL_VERSION_INT`.
pub fn version_minor() -> UInt32 {
  let v = avutil_version()
  (v >> 8) & 0xFFU
}

///|
/// Micro version component of `LIBAVUTIL_VERSION_INT`.
pub fn version_micro() -> UInt32 {
  let v = avutil_version()
  v & 0xFFU
}

///|
/// The `--prefix`/configure string FFmpeg was built with, as UTF-8 bytes
/// (decode with `@utf8.decode_lossy` or use `configuration_string`).
pub fn configuration() -> Bytes {
  mbt_avutil_configuration_bytes()
}

///|
/// `configuration()` decoded as a MoonBit `String`.
pub fn configuration_string() -> String {
  @utf8.decode_lossy(configuration())
}

///|
/// Rescale `a` from a `b_num/b_den` time base to a `c_num/c_den` time
/// base (thin wrapper over the `av_rescale_q` inline).
pub fn rescale_q(
  a : Int64,
  b_num : Int64,
  b_den : Int64,
  c_num : Int64,
  c_den : Int64,
) -> Int64 {
  mbt_avutil_rescale_q(a, b_num, b_den, c_num, c_den)
}

///|
/// `AV_TIME_BASE`: microsecond time base used by AVFormatContext durations.
pub const AV_TIME_BASE : Int32 = 1_000_000

///|
/// `AV_TIME_BASE_Q` numerator (1).
pub const AV_TIME_BASE_Q_NUM : Int64 = 1L

///|
/// `AV_TIME_BASE_Q` denominator (1000000).
pub const AV_TIME_BASE_Q_DEN : Int64 = 1_000_000L

///|
/// `error_message` passthrough (av_strerror lives in libavutil; the
/// implementation is shared via FfmpegRuntime).
pub fn error_message(code : Int32) -> String {
  @FfmpegRuntime.error_message(code)
}

///|
/// Rescale a microsecond timestamp (`AV_TIME_BASE` units) into
/// `num/den` units — the most common `av_rescale_q` call shape.
pub fn rescale_from_microseconds(ts : Int64, num : Int64, den : Int64) -> Int64 {
  rescale_q(ts, AV_TIME_BASE_Q_NUM, AV_TIME_BASE_Q_DEN, num, den)
}

///|
/// `AV_NUM_DATA_POINTERS`: number of plane slots in `AVFrame.data/linesize`.
pub const AV_NUM_DATA_POINTERS : Int32 = 8

///|
/// `AV_PIX_FMT_NONE` (`-1`): no pixel format set — the frame default.
pub const PIX_FMT_NONE : Int32 = -1

///|
/// `AV_PIX_FMT_YUV420P` (`0`).
pub const PIX_FMT_YUV420P : Int32 = 0

///|
/// `AV_PIX_FMT_RGB24` (`2`): packed RGB, 24bpp.
pub const PIX_FMT_RGB24 : Int32 = 2

///|
/// `AV_PIX_FMT_GRAY8` (`8`).
pub const PIX_FMT_GRAY8 : Int32 = 8

///|
/// `AV_PIX_FMT_NV12` (`23`).
pub const PIX_FMT_NV12 : Int32 = 23

///|
/// A rational number `num/den`, mirroring libavutil's `AVRational`.
///
/// MoonBit-side fields are `Int64` for arithmetic convenience; values are
/// narrowed to AVRational's C `int` only inside the rescale glue, so
/// callers must keep `num`/`den` in C `int` range and `den != 0`
/// (see `Rational::is_valid`).
#derive(Eq, Debug)
pub struct Rational {
  num : Int64
  den : Int64
}

///|
/// Build a `Rational` from numerator/denominator (not normalized).
pub fn Rational::new(num : Int64, den : Int64) -> Rational {
  { num, den, }
}

///|
/// `AV_TIME_BASE_Q` as a `Rational` (1/1000000).
pub fn time_base_q() -> Rational {
  { num: AV_TIME_BASE_Q_NUM, den: AV_TIME_BASE_Q_DEN, }
}

///|
/// Whether this rational is a usable libav time base (`den != 0`).
pub fn Rational::is_valid(self : Rational) -> Bool {
  self.den != 0L
}

///|
/// `av_rescale_q(a, self, other)`: rescale `a` from this time base to
/// `other`'s time base.
pub fn Rational::rescale(self : Rational, a : Int64, other : Rational) -> Int64 {
  rescale_q(a, self.num, self.den, other.num, other.den)
}

///|
/// Rescale `a` from time base `b` to time base `c` — struct-shaped
/// sibling of `rescale_q`.
pub fn rescale_q_rational(a : Int64, b : Rational, c : Rational) -> Int64 {
  b.rescale(a, c)
}

///|
/// GC-tracked handle owning an `AVFrame*`. Not `#external`: the value is
/// a MoonBit external-object payload and `#external` would suppress the
/// decref that runs the finalizer (`av_frame_free`, Class A — direct,
/// non-blocking). `close()` is the explicit, idempotent alternative;
/// dropping the last reference frees the frame. After `close`, field
/// accessors read as a fresh empty frame (0 / `PIX_FMT_NONE`).
pub type Frame

///|
/// Alias matching the C type name (`AVFrame`); identical to `Frame`.
pub type AVFrame = Frame

///|
/// A raw C pointer produced by AvUtil glue (an `AVFrame*` or a plane
/// `uint8_t*`). `#external`: a bare pointer with no finalizer — frames
/// are owned through `Frame`, never through this type. `NULL` is a
/// legitimate value; test with `FrameRawPtr::is_null`. Never dereferenced
/// from MoonBit; pass through to other packages' C glue.
#external
pub type FrameRawPtr

///|
/// Cross-package contract (see glue.c): borrowed raw `AVFrame*` for a
/// `Frame` handle, or NULL when the handle is closed/null.
#borrow(frame)
extern "C" fn mbt_avutil_frame_ptr(frame : Frame) -> FrameRawPtr = "mbt_avutil_frame_ptr"

///|
/// Cross-package contract (see glue.c): wrap an owned `AVFrame*` as a
/// `Frame`; the finalizer takes ownership (`av_frame_free` on drop).
/// NULL input yields NULL — check `mbt_avutil_frame_is_null` first when
/// NULL is possible, or use `adopt_raw_frame`.
#borrow(p)
extern "C" fn mbt_avutil_wrap_frame(p : FrameRawPtr) -> Frame = "mbt_avutil_wrap_frame"

///|
/// Cross-package contract (see glue.c): `av_frame_alloc()` unwrapped
/// (raw `AVFrame*`, possibly NULL). Ownership stays with the caller
/// until `mbt_avutil_wrap_frame`.
extern "C" fn mbt_avutil_frame_new_raw() -> FrameRawPtr = "mbt_avutil_frame_new_raw"

///|
/// Cross-package contract (see glue.c): `1` iff the raw pointer is NULL.
#borrow(p)
extern "C" fn mbt_avutil_frame_is_null(p : FrameRawPtr) -> Int32 = "mbt_avutil_frame_is_null"

///|
/// Whether a raw frame/plane pointer is NULL.
pub fn FrameRawPtr::is_null(self : FrameRawPtr) -> Bool {
  mbt_avutil_frame_is_null(self) != 0
}

///|
/// Adopt a raw `AVFrame*` result: `None` iff NULL, else the owning
/// `Frame` (ownership taken, per `mbt_avutil_wrap_frame`).
fn adopt_raw_frame(p : FrameRawPtr) -> Frame? {
  if mbt_avutil_frame_is_null(p) != 0 {
    None
  } else {
    Some(mbt_avutil_wrap_frame(p))
  }
}

///|
/// Allocate a fresh empty frame (`av_frame_alloc`). Raises `FFmpegError`
/// (`ENOMEM`) if libavutil cannot allocate. The returned handle owns the
/// frame; set fields via the `set_*` accessors or fill it with
/// `ref_from`/`make_writable` before handing it to codec/scaler code.
pub fn Frame::new() -> Frame raise @FfmpegRuntime.FFmpegError {
  match adopt_raw_frame(mbt_avutil_frame_new_raw()) {
    Some(frame) => frame
    None => {
      // AVERROR(ENOMEM) on POSIX.
      let code = -12
      raise @FfmpegRuntime.FFmpegError(code~, message=error_message(code))
    }
  }
}

///|
/// Explicitly free the frame (idempotent). The GC finalizer frees it on
/// drop if this is never called; `close` additionally releases buffers
/// deterministically. After `close`, `is_closed` is true and accessors
/// read as an empty frame.
#borrow(frame)
extern "C" fn mbt_avutil_frame_close(frame : Frame) -> Unit = "mbt_avutil_frame_close"

///|
pub fn Frame::close(self : Frame) -> Unit {
  mbt_avutil_frame_close(self)
}

///|
/// Whether `close()` has already released the underlying `AVFrame`.
pub fn Frame::is_closed(self : Frame) -> Bool {
  mbt_avutil_frame_ptr(self).is_null()
}

///|
/// Unreference all buffers/props of this frame (`av_frame_unref`), keeping
/// the allocation reusable. No-op on a closed frame.
#borrow(frame)
extern "C" fn mbt_avutil_frame_unref(frame : Frame) -> Unit = "mbt_avutil_frame_unref"

///|
pub fn Frame::unref(self : Frame) -> Unit {
  mbt_avutil_frame_unref(self)
}

///|
/// Copy `src`'s properties and buffer references into this frame
/// (`av_frame_ref`). `self` must be freshly allocated or unref'd first
/// (libav contract). Raises `FFmpegError` on failure (e.g. closed frame).
#borrow(dst, src)
extern "C" fn mbt_avutil_frame_ref(dst : Frame, src : Frame) -> Int32 = "mbt_avutil_frame_ref"

///|
pub fn Frame::ref_from(
  self : Frame,
  src : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avutil_frame_ref(self, src))
}

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_get_buffer(
  frame : Frame,
  align : Int32,
) -> Int32 = "mbt_avutil_frame_get_buffer"

///|
/// Allocate the frame's plane buffers (`av_frame_get_buffer`) from its
/// width/height/format (video) or nb_samples/sample_rate/channel layout
/// (audio). `align` is the buffer alignment (0 = libav default). Raises
/// `FFmpegError` on failure (e.g. unset dimensions/format, closed frame).
/// After success, `plane_data`/`plane_linesize` report real planes and
/// the frame becomes refcountable (`ref_from`, `make_writable`).
pub fn Frame::get_buffer(
  self : Frame,
  align : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avutil_frame_get_buffer(self, align))
}

///|
/// Ensure this frame's buffers are writable (`av_frame_make_writable`):
/// unshares refcounted buffers when needed. Raises `FFmpegError` on
/// failure (e.g. closed frame).
#borrow(frame)
extern "C" fn mbt_avutil_frame_make_writable(frame : Frame) -> Int32 = "mbt_avutil_frame_make_writable"

///|
pub fn Frame::make_writable(
  self : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avutil_frame_make_writable(self))
}

///|
/// Whether this frame's buffers are writable (`av_frame_is_writable`);
/// false for a closed frame.
#borrow(frame)
extern "C" fn mbt_avutil_frame_is_writable(frame : Frame) -> Int32 = "mbt_avutil_frame_is_writable"

///|
pub fn Frame::is_writable(self : Frame) -> Bool {
  mbt_avutil_frame_is_writable(self) != 0
}

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_width(frame : Frame) -> Int32 = "mbt_avutil_frame_width"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_height(frame : Frame) -> Int32 = "mbt_avutil_frame_height"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_format(frame : Frame) -> Int32 = "mbt_avutil_frame_format"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_nb_samples(frame : Frame) -> Int32 = "mbt_avutil_frame_nb_samples"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_sample_rate(frame : Frame) -> Int32 = "mbt_avutil_frame_sample_rate"

///|
/// Frame width in pixels (0 on a fresh/closed frame).
pub fn Frame::width(self : Frame) -> Int32 {
  mbt_avutil_frame_width(self)
}

///|
/// Frame height in pixels (0 on a fresh/closed frame).
pub fn Frame::height(self : Frame) -> Int32 {
  mbt_avutil_frame_height(self)
}

///|
/// Pixel format (`AVPixelFormat` value, e.g. `PIX_FMT_YUV420P`), or
/// `PIX_FMT_NONE` (-1) on a fresh/closed frame. Audio frames use
/// `nb_samples`/`sample_rate` instead.
pub fn Frame::format(self : Frame) -> Int32 {
  mbt_avutil_frame_format(self)
}

///|
/// Number of audio samples per channel (0 on a fresh/closed frame).
pub fn Frame::nb_samples(self : Frame) -> Int32 {
  mbt_avutil_frame_nb_samples(self)
}

///|
/// Audio sample rate in Hz (0 on a fresh/closed frame).
pub fn Frame::sample_rate(self : Frame) -> Int32 {
  mbt_avutil_frame_sample_rate(self)
}

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_width(frame : Frame, v : Int32) -> Unit = "mbt_avutil_frame_set_width"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_height(frame : Frame, v : Int32) -> Unit = "mbt_avutil_frame_set_height"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_format(frame : Frame, v : Int32) -> Unit = "mbt_avutil_frame_set_format"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_nb_samples(frame : Frame, v : Int32) -> Unit = "mbt_avutil_frame_set_nb_samples"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_sample_rate(
  frame : Frame,
  v : Int32,
) -> Unit = "mbt_avutil_frame_set_sample_rate"

///|
/// Set the pixel width. No-op on a closed frame. Does not allocate plane
/// buffers — decoders/scalers own buffer allocation (`av_frame_get_buffer`
/// lands with the AvCodec milestone).
pub fn Frame::set_width(self : Frame, v : Int32) -> Unit {
  mbt_avutil_frame_set_width(self, v)
}

///|
/// Set the pixel height. No-op on a closed frame.
pub fn Frame::set_height(self : Frame, v : Int32) -> Unit {
  mbt_avutil_frame_set_height(self, v)
}

///|
/// Set the pixel format (`AVPixelFormat` value, e.g. `PIX_FMT_YUV420P`).
/// No-op on a closed frame.
pub fn Frame::set_format(self : Frame, v : Int32) -> Unit {
  mbt_avutil_frame_set_format(self, v)
}

///|
/// Set the audio sample count per channel. No-op on a closed frame.
pub fn Frame::set_nb_samples(self : Frame, v : Int32) -> Unit {
  mbt_avutil_frame_set_nb_samples(self, v)
}

///|
/// Set the audio sample rate (Hz). No-op on a closed frame.
pub fn Frame::set_sample_rate(self : Frame, v : Int32) -> Unit {
  mbt_avutil_frame_set_sample_rate(self, v)
}

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_plane_data(
  frame : Frame,
  index : Int32,
) -> FrameRawPtr = "mbt_avutil_frame_plane_data"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_plane_linesize(
  frame : Frame,
  index : Int32,
) -> Int32 = "mbt_avutil_frame_plane_linesize"

///|
/// Borrowed raw pointer to plane `index`'s data (`frame->data[index]`),
/// for SwScale-style C consumers. NULL when the frame is closed, the
/// index is outside `0..<AV_NUM_DATA_POINTERS`, or the plane has no
/// buffer yet. Test with `FrameRawPtr::is_null`; never dereference or
/// free from MoonBit.
pub fn Frame::plane_data(self : Frame, index : Int32) -> FrameRawPtr {
  mbt_avutil_frame_plane_data(self, index)
}

///|
/// Study stride of plane `index` (`frame->linesize[index]`, may be
/// negative for flipped frames), or 0 when closed/out of range.
pub fn Frame::plane_linesize(self : Frame, index : Int32) -> Int32 {
  mbt_avutil_frame_plane_linesize(self, index)
}

///|
/// GC-tracked handle owning an `AVDictionary*` (string -> string
/// metadata). Not `#external` (see `Frame`): the finalizer calls
/// `av_dict_free` (Class A); `close()` is the explicit idempotent
/// alternative. A fresh dictionary is empty (C NULL slot); after
/// `close`, `get` reads `None` and `count` reads 0, and `set` starts a
/// fresh dictionary.
pub type Dictionary

///|
/// `av_dict_free` shim (see glue.c): wraps an empty dictionary.
extern "C" fn mbt_avutil_dict_new() -> Dictionary = "mbt_avutil_dict_new"

///|
#borrow(dict)
extern "C" fn mbt_avutil_dict_close(dict : Dictionary) -> Unit = "mbt_avutil_dict_close"

///|
#borrow(dict, key, value)
extern "C" fn mbt_avutil_dict_set(
  dict : Dictionary,
  key : Bytes,
  value : Bytes,
) -> Int32 = "mbt_avutil_dict_set"

///|
/// `foundbuf` is a 1-element FixedArray out-channel: 1 iff the key was
/// found (same shape as AvFormat's error buffer).
#borrow(dict, key, foundbuf)
extern "C" fn mbt_avutil_dict_get(
  dict : Dictionary,
  key : Bytes,
  foundbuf : FixedArray[Int32],
) -> Bytes = "mbt_avutil_dict_get"

///|
#borrow(dict)
extern "C" fn mbt_avutil_dict_count(dict : Dictionary) -> Int32 = "mbt_avutil_dict_count"

///|
/// Create an empty string->string dictionary.
pub fn Dictionary::new() -> Dictionary {
  mbt_avutil_dict_new()
}

///|
/// Explicitly free the dictionary (idempotent); see the type doc.
pub fn Dictionary::close(self : Dictionary) -> Unit {
  mbt_avutil_dict_close(self)
}

///|
/// Insert or overwrite `key` -> `value` (`av_dict_set`, flags=0: exact
/// case, strings duplicated by libavutil). Keys/values are UTF-8
/// `String`s without interior NUL. Raises `FFmpegError` on failure.
pub fn Dictionary::set(
  self : Dictionary,
  key : String,
  value : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    mbt_avutil_dict_set(self, @utf8.encode(key), @utf8.encode(value)),
  )
}

///|
/// Look up `key` (`av_dict_get`): `Some(value)` when present (an
/// explicitly stored empty string stays `Some("")`), else `None`.
pub fn Dictionary::get(self : Dictionary, key : String) -> String? {
  let foundbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  let value = mbt_avutil_dict_get(self, @utf8.encode(key), foundbuf)
  if foundbuf[0] != 0 {
    Some(@utf8.decode_lossy(value))
  } else {
    None
  }
}

///|
/// Number of entries (`av_dict_count`; 0 on a fresh/closed dictionary).
pub fn Dictionary::count(self : Dictionary) -> Int32 {
  mbt_avutil_dict_count(self)
}
