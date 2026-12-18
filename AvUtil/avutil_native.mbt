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
extern "C" fn mbt_avutil_license_bytes() -> Bytes = "mbt_avutil_license_bytes"

///|
/// The --prefix/configure string FFmpeg was built with, as UTF-8 bytes.
pub fn configuration() -> Bytes {
  mbt_avutil_configuration_bytes()
}

///|
/// libavutil license string as UTF-8 bytes.
pub fn license() -> Bytes {
  mbt_avutil_license_bytes()
}

///|
fn avutil_strerror_live(_code : Int32) -> String {
  ""
}

///|
fn pix_fmt_from_name_live(_name : String) -> Int32? {
  None
}

///|
fn pix_fmt_name_live(_code : Int32) -> String {
  ""
}

///|
fn sample_fmt_from_name_live(_name : String) -> Int32? {
  None
}

///|
fn sample_fmt_name_live(_code : Int32) -> String {
  ""
}

///|
fn sample_fmt_bytes_live(_code : Int32) -> Int32? {
  None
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
#borrow(frame)
extern "C" fn mbt_avutil_frame_plane_bytes(
  frame : Frame,
  index : Int32,
  length : Int32,
) -> Bytes = "mbt_avutil_frame_plane_bytes"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_last_plane_ok(frame : Frame) -> Int32 = "mbt_avutil_frame_last_plane_ok"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_plane_size(frame : Frame, plane : Int) -> Int = "mbt_avutil_frame_plane_size"

///|
#borrow(frame, dst)
extern "C" fn mbt_avutil_frame_read_plane_into(
  frame : Frame,
  plane : Int,
  dst : FixedArray[Byte],
  dst_len : Int,
) -> Int = "mbt_avutil_frame_read_plane_into"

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
  let data = mbt_avutil_frame_plane_bytes(self, index, length)
  if mbt_avutil_frame_last_plane_ok(self) != 0 {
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
/// Return the exact byte length of plane without allocating a Bytes.
/// Raises FFmpegError(InvalidArg) if the frame is closed, plane is out of
/// range, or the plane has no allocated data buffer.
pub fn Frame::plane_size(
  self : Frame,
  plane : Int,
) -> Int raise @FfmpegRuntime.FFmpegError {
  let n = mbt_avutil_frame_plane_size(self, plane)
  if n < 0 {
    @FfmpegRuntime.check(n)
  }
  n
}

///|
/// Copy plane bytes directly into caller-provided dst with bounds checking,
/// returning the number of bytes written (zero heap allocation).
/// Raises FFmpegError(InvalidArg) if the frame is closed, plane is invalid
/// or unallocated, or dst.length() < plane_size(plane).
pub fn Frame::read_plane_into(
  self : Frame,
  plane : Int,
  dst : FixedArray[Byte],
) -> Int raise @FfmpegRuntime.FFmpegError {
  let n = mbt_avutil_frame_read_plane_into(self, plane, dst, dst.length())
  if n < 0 {
    @FfmpegRuntime.check(n)
  }
  n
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

///|
#borrow(dict, key)
extern "C" fn mbt_avutil_dict_remove(dict : Dictionary, key : Bytes) -> Int32 = "mbt_avutil_dict_remove"

///|
/// Remove `key` (`av_dict_set` with a NULL value). No-op if missing.
pub fn Dictionary::remove(
  self : Dictionary,
  key : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avutil_dict_remove(self, @utf8.encode(key)))
}

///|
#borrow(dict)
extern "C" fn mbt_avutil_dict_key_at(dict : Dictionary, index : Int32) -> Bytes = "mbt_avutil_dict_key_at"

///|
#borrow(dict)
extern "C" fn mbt_avutil_dict_value_at(
  dict : Dictionary,
  index : Int32,
) -> Bytes = "mbt_avutil_dict_value_at"

///|
/// All key/value pairs in iteration order (`av_dict_iterate`).
pub fn Dictionary::entries(self : Dictionary) -> Array[(String, String)] {
  let n = self.count().to_int()
  let out : Array[(String, String)] = []
  for i in 0..<n {
    let idx = i.to_int()
    let k = @utf8.decode_lossy(mbt_avutil_dict_key_at(self, idx))
    let v = @utf8.decode_lossy(mbt_avutil_dict_value_at(self, idx))
    out.push((k, v))
  }
  out
}

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_pts(frame : Frame) -> Int64 = "mbt_avutil_frame_pts"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_pts(frame : Frame, v : Int64) -> Unit = "mbt_avutil_frame_set_pts"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_pkt_dts(frame : Frame) -> Int64 = "mbt_avutil_frame_pkt_dts"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_pkt_dts(frame : Frame, v : Int64) -> Unit = "mbt_avutil_frame_set_pkt_dts"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_duration(frame : Frame) -> Int64 = "mbt_avutil_frame_duration"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_duration(frame : Frame, v : Int64) -> Unit = "mbt_avutil_frame_set_duration"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_time_base_num(frame : Frame) -> Int64 = "mbt_avutil_frame_time_base_num"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_time_base_den(frame : Frame) -> Int64 = "mbt_avutil_frame_time_base_den"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_time_base(
  frame : Frame,
  num : Int64,
  den : Int64,
) -> Unit = "mbt_avutil_frame_set_time_base"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_key_frame(frame : Frame) -> Int32 = "mbt_avutil_frame_key_frame"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_key_frame(frame : Frame, v : Int32) -> Unit = "mbt_avutil_frame_set_key_frame"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_pict_type(frame : Frame) -> Int32 = "mbt_avutil_frame_pict_type"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_pict_type(frame : Frame, v : Int32) -> Unit = "mbt_avutil_frame_set_pict_type"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_color_range(frame : Frame) -> Int32 = "mbt_avutil_frame_color_range"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_color_range(
  frame : Frame,
  v : Int32,
) -> Unit = "mbt_avutil_frame_set_color_range"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_color_primaries(frame : Frame) -> Int32 = "mbt_avutil_frame_color_primaries"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_color_primaries(
  frame : Frame,
  v : Int32,
) -> Unit = "mbt_avutil_frame_set_color_primaries"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_color_trc(frame : Frame) -> Int32 = "mbt_avutil_frame_color_trc"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_color_trc(frame : Frame, v : Int32) -> Unit = "mbt_avutil_frame_set_color_trc"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_colorspace(frame : Frame) -> Int32 = "mbt_avutil_frame_colorspace"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_colorspace(frame : Frame, v : Int32) -> Unit = "mbt_avutil_frame_set_colorspace"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_channels(frame : Frame) -> Int32 = "mbt_avutil_frame_channels"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_set_channels(frame : Frame, v : Int32) -> Unit = "mbt_avutil_frame_set_channels"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_ch_layout_describe(frame : Frame) -> Bytes = "mbt_avutil_frame_ch_layout_describe"

///|
#borrow(src)
extern "C" fn mbt_avutil_frame_clone(src : Frame) -> FrameRawPtr = "mbt_avutil_frame_clone"

///|
#borrow(dst, src)
extern "C" fn mbt_avutil_frame_copy_props(dst : Frame, src : Frame) -> Int32 = "mbt_avutil_frame_copy_props"

///|
/// Presentation timestamp (`AV_NOPTS_VALUE` on a fresh frame; 0 if closed).
pub fn Frame::pts(self : Frame) -> Int64 {
  mbt_avutil_frame_pts(self)
}

///|
pub fn Frame::set_pts(self : Frame, v : Int64) -> Unit {
  mbt_avutil_frame_set_pts(self, v)
}

///|
/// Packet DTS copied onto this frame.
pub fn Frame::pkt_dts(self : Frame) -> Int64 {
  mbt_avutil_frame_pkt_dts(self)
}

///|
pub fn Frame::set_pkt_dts(self : Frame, v : Int64) -> Unit {
  mbt_avutil_frame_set_pkt_dts(self, v)
}

///|
/// Frame duration in `time_base` units (0 if unknown/closed).
pub fn Frame::duration(self : Frame) -> Int64 {
  mbt_avutil_frame_duration(self)
}

///|
pub fn Frame::set_duration(self : Frame, v : Int64) -> Unit {
  mbt_avutil_frame_set_duration(self, v)
}

///|
/// Timestamp time base (`0/0` on a closed frame, `0/1` on a fresh one).
pub fn Frame::time_base(self : Frame) -> Rational {
  Rational::new(
    mbt_avutil_frame_time_base_num(self),
    mbt_avutil_frame_time_base_den(self),
  )
}

///|
pub fn Frame::set_time_base(self : Frame, tb : Rational) -> Unit {
  mbt_avutil_frame_set_time_base(self, tb.num, tb.den)
}

///|
/// Whether this is a key frame (`AV_FRAME_FLAG_KEY` / `key_frame`).
pub fn Frame::key_frame(self : Frame) -> Bool {
  mbt_avutil_frame_key_frame(self) != 0
}

///|
pub fn Frame::set_key_frame(self : Frame, v : Bool) -> Unit {
  mbt_avutil_frame_set_key_frame(self, if v { 1 } else { 0 })
}

///|
/// Picture type (`AV_PICTURE_TYPE_*`).
pub fn Frame::pict_type(self : Frame) -> Int32 {
  mbt_avutil_frame_pict_type(self)
}

///|
pub fn Frame::set_pict_type(self : Frame, v : Int32) -> Unit {
  mbt_avutil_frame_set_pict_type(self, v)
}

///|
pub fn Frame::color_range(self : Frame) -> Int32 {
  mbt_avutil_frame_color_range(self)
}

///|
pub fn Frame::set_color_range(self : Frame, v : Int32) -> Unit {
  mbt_avutil_frame_set_color_range(self, v)
}

///|
pub fn Frame::color_primaries(self : Frame) -> Int32 {
  mbt_avutil_frame_color_primaries(self)
}

///|
pub fn Frame::set_color_primaries(self : Frame, v : Int32) -> Unit {
  mbt_avutil_frame_set_color_primaries(self, v)
}

///|
pub fn Frame::color_trc(self : Frame) -> Int32 {
  mbt_avutil_frame_color_trc(self)
}

///|
pub fn Frame::set_color_trc(self : Frame, v : Int32) -> Unit {
  mbt_avutil_frame_set_color_trc(self, v)
}

///|
pub fn Frame::colorspace(self : Frame) -> Int32 {
  mbt_avutil_frame_colorspace(self)
}

///|
pub fn Frame::set_colorspace(self : Frame, v : Int32) -> Unit {
  mbt_avutil_frame_set_colorspace(self, v)
}

///|
/// Audio channel count (`AVChannelLayout.nb_channels`; 0 if unset/closed).
pub fn Frame::channels(self : Frame) -> Int32 {
  mbt_avutil_frame_channels(self)
}

///|
/// Set the channel count via `av_channel_layout_default`. No-op if closed.
pub fn Frame::set_channels(self : Frame, v : Int32) -> Unit {
  mbt_avutil_frame_set_channels(self, v)
}

///|
/// `av_channel_layout_describe` of this frame's layout (empty if unset).
pub fn Frame::ch_layout_describe(self : Frame) -> String {
  @utf8.decode_lossy(mbt_avutil_frame_ch_layout_describe(self))
}

///|
/// `av_frame_clone`: allocate a new frame referencing `self`'s buffers.
pub fn Frame::clone(self : Frame) -> Frame raise @FfmpegRuntime.FFmpegError {
  match adopt_raw_frame(mbt_avutil_frame_clone(self)) {
    Some(frame) => frame
    None => {
      let code = @FfmpegRuntime.averror_einval()
      raise @FfmpegRuntime.FFmpegError(code~, message=error_message(code))
    }
  }
}

///|
/// Copy metadata fields from `src` (`av_frame_copy_props`). Does not copy
/// plane buffers, width/height, format, or channel layout.
pub fn Frame::copy_props(
  self : Frame,
  src : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avutil_frame_copy_props(self, src))
}

///|
extern "C" fn mbt_avutil_log_get_level() -> Int32 = "mbt_avutil_log_get_level"

///|
extern "C" fn mbt_avutil_log_set_level(level : Int32) -> Unit = "mbt_avutil_log_set_level"

///|
fn log_get_level() -> Int32 {
  mbt_avutil_log_get_level()
}

///|
fn log_set_level(level : Int32) -> Unit {
  mbt_avutil_log_set_level(level)
}

///|
/// GC-tracked handle owning an `AVAudioFifo*`. Not `#external` (see
/// `Frame`): the finalizer calls `av_audio_fifo_free` (Class A);
/// `close()` is the explicit idempotent alternative.
pub type AudioFifo

///|
extern "C" fn mbt_avutil_fifo_new(
  sample_fmt : Int32,
  channels : Int32,
  nb_samples : Int32,
) -> AudioFifo = "mbt_avutil_fifo_new"

///|
#borrow(fifo)
extern "C" fn mbt_avutil_fifo_is_null(fifo : AudioFifo) -> Int32 = "mbt_avutil_fifo_is_null"

///|
#borrow(fifo)
extern "C" fn mbt_avutil_fifo_close(fifo : AudioFifo) -> Unit = "mbt_avutil_fifo_close"

///|
#borrow(fifo)
extern "C" fn mbt_avutil_fifo_size(fifo : AudioFifo) -> Int32 = "mbt_avutil_fifo_size"

///|
#borrow(fifo)
extern "C" fn mbt_avutil_fifo_space(fifo : AudioFifo) -> Int32 = "mbt_avutil_fifo_space"

///|
#borrow(fifo)
extern "C" fn mbt_avutil_fifo_realloc(
  fifo : AudioFifo,
  nb_samples : Int32,
) -> Int32 = "mbt_avutil_fifo_realloc"

///|
#borrow(fifo, data)
extern "C" fn mbt_avutil_fifo_write_bytes(
  fifo : AudioFifo,
  data : Bytes,
  nb_samples : Int32,
) -> Int32 = "mbt_avutil_fifo_write_bytes"

///|
#borrow(fifo)
extern "C" fn mbt_avutil_fifo_read_bytes(
  fifo : AudioFifo,
  nb_samples : Int32,
) -> Bytes = "mbt_avutil_fifo_read_bytes"

///|
#borrow(fifo)
extern "C" fn mbt_avutil_fifo_peek_bytes(
  fifo : AudioFifo,
  nb_samples : Int32,
) -> Bytes = "mbt_avutil_fifo_peek_bytes"

///|
#borrow(fifo)
extern "C" fn mbt_avutil_fifo_last_err(fifo : AudioFifo) -> Int32 = "mbt_avutil_fifo_last_err"

///|
#borrow(fifo)
extern "C" fn mbt_avutil_fifo_drain(
  fifo : AudioFifo,
  nb_samples : Int32,
) -> Int32 = "mbt_avutil_fifo_drain"

///|
#borrow(fifo)
extern "C" fn mbt_avutil_fifo_reset(fifo : AudioFifo) -> Unit = "mbt_avutil_fifo_reset"

///|
/// Allocate an audio FIFO (`av_audio_fifo_alloc`) with room for
/// `nb_samples` samples of `sample_fmt`/`channels`.
pub fn AudioFifo::new(
  sample_fmt : Int32,
  channels : Int32,
  nb_samples : Int32,
) -> AudioFifo raise @FfmpegRuntime.FFmpegError {
  let fifo = mbt_avutil_fifo_new(sample_fmt, channels, nb_samples)
  if mbt_avutil_fifo_is_null(fifo) != 0 {
    let code = @FfmpegRuntime.averror_einval()
    raise @FfmpegRuntime.FFmpegError(code~, message=error_message(code))
  }
  fifo
}

///|
pub fn AudioFifo::close(self : AudioFifo) -> Unit {
  mbt_avutil_fifo_close(self)
}

///|
/// Samples currently stored (`av_audio_fifo_size`).
pub fn AudioFifo::size(self : AudioFifo) -> Int32 {
  mbt_avutil_fifo_size(self)
}

///|
/// Free sample slots without realloc (`av_audio_fifo_space`).
pub fn AudioFifo::space(self : AudioFifo) -> Int32 {
  mbt_avutil_fifo_space(self)
}

///|
/// Reallocate the FIFO to hold `nb_samples` samples.
pub fn AudioFifo::realloc(
  self : AudioFifo,
  nb_samples : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avutil_fifo_realloc(self, nb_samples))
}

///|
/// Write `nb_samples` samples from a packed-or-planar `Bytes` buffer
/// (`av_samples_fill_arrays` layout, align=1). Auto-grows the FIFO.
pub fn AudioFifo::write_bytes(
  self : AudioFifo,
  data : Bytes,
  nb_samples : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let n = mbt_avutil_fifo_write_bytes(self, data, nb_samples)
  if n < 0 {
    @FfmpegRuntime.check(n)
  }
}

///|
/// Read up to `nb_samples` samples into a fresh `Bytes` buffer.
pub fn AudioFifo::read_bytes(
  self : AudioFifo,
  nb_samples : Int32,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  let data = mbt_avutil_fifo_read_bytes(self, nb_samples)
  let err = mbt_avutil_fifo_last_err(self)
  if err < 0 {
    @FfmpegRuntime.check(err)
  }
  data
}

///|
/// Peek up to `nb_samples` samples without consuming them.
pub fn AudioFifo::peek_bytes(
  self : AudioFifo,
  nb_samples : Int32,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  let data = mbt_avutil_fifo_peek_bytes(self, nb_samples)
  let err = mbt_avutil_fifo_last_err(self)
  if err < 0 {
    @FfmpegRuntime.check(err)
  }
  data
}

///|
/// Discard `nb_samples` samples (`av_audio_fifo_drain`).
pub fn AudioFifo::drain(
  self : AudioFifo,
  nb_samples : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avutil_fifo_drain(self, nb_samples))
}

///|
/// Empty the FIFO without freeing it (`av_audio_fifo_reset`).
pub fn AudioFifo::reset(self : AudioFifo) -> Unit {
  mbt_avutil_fifo_reset(self)
}

// ------------------------------------------------------------------
// HwDeviceContext: owning AVBufferRef* (AVHWDeviceContext)
// ------------------------------------------------------------------

///|
/// GC-tracked handle owning an `AVBufferRef*` (`AVHWDeviceContext`).
/// Not `#external`: the Class-A finalizer calls `av_buffer_unref`.
pub type HwDeviceContext

///|
#external
priv type NullableHwDeviceContext

///|
#borrow(name)
extern "C" fn mbt_avutil_hwdevice_find_type_by_name(name : Bytes) -> Int32 = "mbt_avutil_hwdevice_find_type_by_name"

///|
extern "C" fn mbt_avutil_hwdevice_get_type_name(device_type : Int32) -> Bytes = "mbt_avutil_hwdevice_get_type_name"

///|
extern "C" fn mbt_avutil_hwdevice_iterate_types(prev : Int32) -> Int32 = "mbt_avutil_hwdevice_iterate_types"

///|
#borrow(device, errbuf)
extern "C" fn mbt_avutil_hwdevice_create(
  device_type : Int32,
  device : Bytes,
  errbuf : FixedArray[Int32],
) -> NullableHwDeviceContext = "mbt_avutil_hwdevice_create"

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_hwdevice_is_null(p : NullableHwDeviceContext) -> Int32 = "mbt_ffmpeg_hwdevice_is_null"

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_assume_hwdevice(
  p : NullableHwDeviceContext,
) -> HwDeviceContext = "mbt_ffmpeg_assume_hwdevice"

///|
#borrow(ctx)
extern "C" fn mbt_avutil_hwdevice_close(ctx : HwDeviceContext) -> Unit = "mbt_avutil_hwdevice_close"

///|
/// `av_hwdevice_find_type_by_name`. Returns `HWDEVICE_TYPE_NONE` when
/// the name is unknown or not compiled into this libavutil.
pub fn hwdevice_find_type_by_name(name : String) -> Int32 {
  mbt_avutil_hwdevice_find_type_by_name(@utf8.encode(name))
}

///|
/// `av_hwdevice_get_type_name`. Empty string for `NONE` / unknown.
pub fn hwdevice_get_type_name(device_type : Int32) -> String {
  @utf8.decode_lossy(mbt_avutil_hwdevice_get_type_name(device_type))
}

///|
/// `av_hwdevice_iterate_types`.
pub fn hwdevice_iterate_types(prev : Int32) -> Int32 {
  mbt_avutil_hwdevice_iterate_types(prev)
}

///|
/// `av_hwdevice_ctx_create`. `device` is the optional device string
/// (VAAPI render node, CUDA index, …); empty uses the implementation
/// default. Missing hardware on headless CI raises `FFmpegError`.
pub fn HwDeviceContext::create(
  device_type : Int32,
  device~ : String = "",
) -> HwDeviceContext raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  let p = mbt_avutil_hwdevice_create(device_type, @utf8.encode(device), errbuf)
  if mbt_ffmpeg_hwdevice_is_null(p) != 0 {
    let code = errbuf[0]
    let code = if code == 0 { @FfmpegRuntime.averror_einval() } else { code }
    raise @FfmpegRuntime.FFmpegError(code~, message=error_message(code))
  }
  mbt_ffmpeg_assume_hwdevice(p)
}

///|
/// Explicit, idempotent close (`av_buffer_unref`).
pub fn HwDeviceContext::close(self : HwDeviceContext) -> Unit {
  mbt_avutil_hwdevice_close(self)
}

// ------------------------------------------------------------------
// HwFramesContext: owning AVBufferRef* (AVHWFramesContext)
// ------------------------------------------------------------------

///|
/// GC-tracked handle owning an AVBufferRef* (AVHWFramesContext).
pub type HwFramesContext

///|
#external
priv type NullableHwFramesContext

///|
#borrow(dev, errbuf)
extern "C" fn mbt_avutil_hwframes_create(
  dev : HwDeviceContext,
  format : Int32,
  sw_format : Int32,
  width : Int32,
  height : Int32,
  initial_pool_size : Int32,
  errbuf : FixedArray[Int32],
) -> NullableHwFramesContext = "mbt_avutil_hwframes_create"

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_hwframes_is_null(p : NullableHwFramesContext) -> Int32 = "mbt_ffmpeg_hwframes_is_null"

///|
#borrow(p)
extern "C" fn mbt_ffmpeg_assume_hwframes(
  p : NullableHwFramesContext,
) -> HwFramesContext = "mbt_ffmpeg_assume_hwframes"

///|
#borrow(frames, frame)
extern "C" fn mbt_avutil_hwframes_get_buffer(
  frames : HwFramesContext,
  frame : Frame,
) -> Int32 = "mbt_avutil_hwframes_get_buffer"

///|
#borrow(frames)
extern "C" fn mbt_avutil_hwframes_format(frames : HwFramesContext) -> Int32 = "mbt_avutil_hwframes_format"

///|
#borrow(frames)
extern "C" fn mbt_avutil_hwframes_sw_format(frames : HwFramesContext) -> Int32 = "mbt_avutil_hwframes_sw_format"

///|
#borrow(frames)
extern "C" fn mbt_avutil_hwframes_width(frames : HwFramesContext) -> Int32 = "mbt_avutil_hwframes_width"

///|
#borrow(frames)
extern "C" fn mbt_avutil_hwframes_height(frames : HwFramesContext) -> Int32 = "mbt_avutil_hwframes_height"

///|
#borrow(frames)
extern "C" fn mbt_avutil_hwframes_close(frames : HwFramesContext) -> Unit = "mbt_avutil_hwframes_close"

///|
#borrow(dst, src)
extern "C" fn mbt_avutil_frame_hw_transfer_data(
  dst : Frame,
  src : Frame,
  flags : Int32,
) -> Int32 = "mbt_avutil_frame_hw_transfer_data"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_is_hw_frame(frame : Frame) -> Int32 = "mbt_avutil_frame_is_hw_frame"

///|
/// Allocate and initialize an AVHWFramesContext bound to dev.
pub fn HwFramesContext::create(
  dev : HwDeviceContext,
  format : Int32,
  sw_format : Int32,
  width : Int32,
  height : Int32,
  initial_pool_size~ : Int32 = 0,
) -> HwFramesContext raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  let p = mbt_avutil_hwframes_create(
    dev, format, sw_format, width, height, initial_pool_size, errbuf,
  )
  if mbt_ffmpeg_hwframes_is_null(p) != 0 {
    let code = errbuf[0]
    let code = if code == 0 { @FfmpegRuntime.averror_einval() } else { code }
    raise @FfmpegRuntime.FFmpegError(code~, message=error_message(code))
  }
  mbt_ffmpeg_assume_hwframes(p)
}

///|
/// Allocate a hardware surface from this pool into frame (av_hwframe_get_buffer).
pub fn HwFramesContext::get_buffer(
  self : HwFramesContext,
  frame : Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avutil_hwframes_get_buffer(self, frame))
}

///|
/// Hardware pixel format (AVHWFramesContext.format), or PIX_FMT_NONE when closed.
pub fn HwFramesContext::format(self : HwFramesContext) -> Int32 {
  mbt_avutil_hwframes_format(self)
}

///|
/// Software pixel format (AVHWFramesContext.sw_format), or PIX_FMT_NONE when closed.
pub fn HwFramesContext::sw_format(self : HwFramesContext) -> Int32 {
  mbt_avutil_hwframes_sw_format(self)
}

///|
/// Frame width (AVHWFramesContext.width), or 0 when closed.
pub fn HwFramesContext::width(self : HwFramesContext) -> Int32 {
  mbt_avutil_hwframes_width(self)
}

///|
/// Frame height (AVHWFramesContext.height), or 0 when closed.
pub fn HwFramesContext::height(self : HwFramesContext) -> Int32 {
  mbt_avutil_hwframes_height(self)
}

///|
/// Explicit, idempotent close (av_buffer_unref).
pub fn HwFramesContext::close(self : HwFramesContext) -> Unit {
  mbt_avutil_hwframes_close(self)
}

///|
/// Transfer frame data between a hardware surface and a software frame (av_hwframe_transfer_data).
pub fn Frame::hw_transfer_data(
  dst : Frame,
  src : Frame,
  flags~ : Int32 = 0,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avutil_frame_hw_transfer_data(dst, src, flags))
}

///|
/// Returns true iff frame->hw_frames_ctx != NULL.
pub fn Frame::is_hw_frame(self : Frame) -> Bool {
  mbt_avutil_frame_is_hw_frame(self) != 0
}

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_side_data_count(frame : Frame) -> Int32 = "mbt_avutil_frame_side_data_count"

///|
#borrow(frame)
extern "C" fn mbt_avutil_frame_side_data_type_at(
  frame : Frame,
  index : Int32,
) -> Int32 = "mbt_avutil_frame_side_data_type_at"

///|
#borrow(frame, foundbuf)
extern "C" fn mbt_avutil_frame_side_data_get(
  frame : Frame,
  data_type : Int32,
  foundbuf : FixedArray[Int32],
) -> Bytes = "mbt_avutil_frame_side_data_get"

///|
#borrow(frame, data)
extern "C" fn mbt_avutil_frame_add_side_data(
  frame : Frame,
  data_type : Int32,
  data : Bytes,
) -> Int32 = "mbt_avutil_frame_add_side_data"

///|
/// Return all side_data type IDs currently attached to this Frame.
pub fn Frame::side_data_types(self : Frame) -> Array[Int32] {
  let n = mbt_avutil_frame_side_data_count(self)
  let out : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    let t = mbt_avutil_frame_side_data_type_at(self, i)
    if t >= 0 {
      out.push(t)
    }
  }
  out
}

///|
/// Read a copy of the side_data payload for data_type, or None if absent.
pub fn Frame::side_data(self : Frame, data_type : Int32) -> Bytes? {
  let foundbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  let b = mbt_avutil_frame_side_data_get(self, data_type, foundbuf)
  if foundbuf[0] != 0 {
    Some(b)
  } else {
    None
  }
}

///|
/// Attach or replace a side_data entry of data_type on this Frame.
pub fn Frame::add_side_data(
  self : Frame,
  data_type : Int32,
  data : Bytes,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avutil_frame_add_side_data(self, data_type, data))
}
