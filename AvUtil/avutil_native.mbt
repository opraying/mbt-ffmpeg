///|
// Native backend for opraying/ffmpeg/AvUtil (libavutil C glue).

///|
extern "C" fn avutil_version() -> UInt32 = "avutil_version"

///|
extern "C" fn mbt_avutil_configuration_bytes() -> Bytes = "mbt_avutil_configuration_bytes"

///|
extern "C" fn mbt_avutil_rescale_q(
  a : Int64,
  b_num : Int64,
  b_den : Int64,
  c_num : Int64,
  c_den : Int64,
) -> Int64 = "mbt_avutil_rescale_q"

///|
/// The --prefix/configure string FFmpeg was built with, as UTF-8 bytes.
pub fn configuration() -> Bytes {
  mbt_avutil_configuration_bytes()
}

///|
/// Rescale a from a b_num/b_den time base to a c_num/c_den time base.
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
priv type FrameRawPtr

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
  mbt_avutil_frame_is_null(mbt_avutil_frame_ptr(self)) != 0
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
extern "C" fn mbt_avutil_frame_has_plane(frame : Frame, index : Int32) -> Int32 = "mbt_avutil_frame_has_plane"

///|
#borrow(frame, ok_out)
extern "C" fn mbt_avutil_frame_plane_bytes(
  frame : Frame,
  index : Int32,
  length : Int32,
  ok_out : FixedArray[Int32],
) -> Bytes = "mbt_avutil_frame_plane_bytes"

///|
#borrow(frame, src)
extern "C" fn mbt_avutil_frame_copy_plane_from(
  frame : Frame,
  index : Int32,
  src : Bytes,
) -> Int32 = "mbt_avutil_frame_copy_plane_from"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_plane_linesize(
  frame : Frame,
  index : Int32,
) -> Int32 = "mbt_avutil_frame_plane_linesize"

///|
/// Whether plane index has an allocated data buffer (frame->data[index] != NULL).
pub fn Frame::has_plane(self : Frame, index : Int32) -> Bool {
  mbt_avutil_frame_has_plane(self, index) != 0
}

///|
/// Copy length bytes out of plane index into a fresh MoonBit Bytes.
/// Returns None if the frame is closed, index is out of range, the plane
/// is unallocated, or length < 0.
pub fn Frame::plane_bytes(
  self : Frame,
  index : Int32,
  length : Int32,
) -> Bytes? {
  if length < 0 {
    return None
  }
  let ok_out : FixedArray[Int32] = FixedArray::make(1, 0)
  let data = mbt_avutil_frame_plane_bytes(self, index, length, ok_out)
  if ok_out[0] != 0 {
    Some(data)
  } else {
    None
  }
}

///|
/// Copy src bytes into plane index of a writable frame (calling
/// av_frame_make_writable if needed). Raises FFmpegError on invalid
/// plane/closed frame or out-of-bounds write.
pub fn Frame::copy_plane_from(
  self : Frame,
  index : Int32,
  src : Bytes,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avutil_frame_copy_plane_from(self, index, src))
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
