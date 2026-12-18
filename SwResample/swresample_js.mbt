///|
// JS/Wasm backend for opraying/ffmpeg/SwResample.
//
// Live resampling talks to `globalThis.__mbt_ffmpeg_wasm` (wasm/bridge.mjs)
// through the handle-table C-ABI in wasm/mbt_ffmpeg_wasm.c. Handles are
// positive int32 slots; i64 values split as lo/hi; convert/flush output
// frames arrive via `mbt_wasm_last_handle`. Temporary Wasm buffers from
// `allocBytes` are always `free`d. When the bridge is not ready,
// C-backed operations raise `FFmpegError::not_initialized`.

///|
fn swresample_version() -> UInt32 {
  if @FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.wasm_call0("mbt_wasm_swresample_version").reinterpret_as_uint()
  } else {
    0U
  }
}

///|
pub fn configuration() -> Bytes {
  if @FfmpegRuntime.is_wasm_ready() {
    let s = @FfmpegRuntime.wasm_call_string0(
      "mbt_wasm_swresample_configuration",
    )
    if !s.is_empty() {
      return @utf8.encode(s)
    }
  }
  @utf8.encode("js-wasm (uninitialized)")
}

///|
extern "js" fn js_swr_call1(name : String, a0 : Int32) -> Int32 =
  #| (name, a0) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   try { return b.call(name, a0 | 0) | 0; }
  #|   catch { return -1347179086; }
  #| }

///|
extern "js" fn js_swr_call2(name : String, a0 : Int32, a1 : Int32) -> Int32 =
  #| (name, a0, a1) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   try { return b.call(name, a0 | 0, a1 | 0) | 0; }
  #|   catch { return -1347179086; }
  #| }

///|
extern "js" fn js_swr_call4(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2, a3) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   try { return b.call(name, a0 | 0, a1 | 0, a2 | 0, a3 | 0) | 0; }
  #|   catch { return -1347179086; }
  #| }

///|
extern "js" fn js_swr_open(
  in_layout : UInt64,
  in_fmt : Int32,
  in_rate : Int32,
  out_layout : UInt64,
  out_fmt : Int32,
  out_rate : Int32,
) -> Int32 =
  #| (in_layout, in_fmt, in_rate, out_layout, out_fmt, out_rate) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   const split = (v) => {
  #|     const x = BigInt(v);
  #|     return [Number(x & 0xffffffffn) | 0, Number((x >> 32n) & 0xffffffffn) | 0];
  #|   };
  #|   const [ilo, ihi] = split(in_layout);
  #|   const [olo, ohi] = split(out_layout);
  #|   try {
  #|     return b.call(
  #|       "mbt_wasm_swresample_open",
  #|       ilo, ihi, in_fmt | 0, in_rate | 0, olo, ohi, out_fmt | 0, out_rate | 0,
  #|     ) | 0;
  #|   } catch { return -1347179086; }
  #| }

///|
extern "js" fn js_swr_get_delay(handle : Int32, base : Int64) -> Int64 =
  #| (handle, base) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return 0n;
  #|   const x = BigInt(base);
  #|   const lo = Number(x & 0xffffffffn) | 0;
  #|   const hi = Number((x >> 32n) & 0xffffffffn) | 0;
  #|   try {
  #|     const rc = b.call("mbt_wasm_swresample_get_delay", handle | 0, lo, hi) | 0;
  #|     if (rc < 0) return 0n;
  #|     const rlo = b.call("mbt_wasm_last_i64_lo") | 0;
  #|     const rhi = b.call("mbt_wasm_last_i64_hi") | 0;
  #|     return BigInt.asIntN(64, BigInt(rlo >>> 0) | (BigInt(rhi >>> 0) << 32n));
  #|   } catch { return 0n; }
  #| }

///|
extern "js" fn js_swr_prepare(frame_h : Int32, layout : UInt64) -> Int32 =
  #| (frame_h, layout) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   const x = BigInt(layout);
  #|   const lo = Number(x & 0xffffffffn) | 0;
  #|   const hi = Number((x >> 32n) & 0xffffffffn) | 0;
  #|   try {
  #|     return b.call("mbt_wasm_swresample_prepare_audio_frame", frame_h | 0, lo, hi) | 0;
  #|   } catch { return -1347179086; }
  #| }

///|
pub struct Context {
  priv mut closed : Bool
  priv mut handle : Int32
  priv params : Params
}

///|
fn require_wasm(op : String) -> Unit raise @FfmpegRuntime.FFmpegError {
  if !@FfmpegRuntime.is_wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized(op)
  }
}

///|
fn require_open(
  target : Context,
  op : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if target.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm(op)
  if target.handle <= 0 {
    raise @FfmpegRuntime.FFmpegError::not_initialized(op)
  }
}

///|
fn frame_close_slot(handle : Int32) -> Unit {
  if handle > 0 {
    let _ = js_swr_call1("mbt_wasm_frame_close", handle)
  }
}

///|
fn swr_free_slot(handle : Int32) -> Unit {
  if handle > 0 {
    let _ = js_swr_call1("mbt_wasm_swresample_free", handle)
  }
}

///|
fn each_plane(
  f : (Int32) -> Unit raise @FfmpegRuntime.FFmpegError,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  f(0)
  f(1)
  f(2)
  f(3)
  f(4)
  f(5)
  f(6)
  f(7)
}

///|
fn upload_audio_frame(
  frame : @AvUtil.Frame,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  if frame.is_closed() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let id = @FfmpegRuntime.wasm_call0("mbt_wasm_frame_new")
  if id <= 0 {
    if id < 0 {
      @FfmpegRuntime.check(id)
    }
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  let frc = js_swr_call2("mbt_wasm_frame_set_format", id, frame.format())
  let nrc = js_swr_call2(
    "mbt_wasm_frame_set_nb_samples",
    id,
    frame.nb_samples(),
  )
  let rrc = js_swr_call2(
    "mbt_wasm_frame_set_sample_rate",
    id,
    frame.sample_rate(),
  )
  if frc < 0 || nrc < 0 || rrc < 0 {
    frame_close_slot(id)
    let code = if frc < 0 { frc } else if nrc < 0 { nrc } else { rrc }
    @FfmpegRuntime.check(code)
  }
  if frame.channels() > 0 {
    ignore(js_swr_call2("mbt_wasm_frame_set_channels", id, frame.channels()))
  }
  let brc = js_swr_call2("mbt_wasm_frame_get_buffer", id, 0)
  if brc < 0 {
    frame_close_slot(id)
    @FfmpegRuntime.check(brc)
  }
  each_plane(fn(idx) raise @FfmpegRuntime.FFmpegError {
    if !frame.has_plane(idx) {
      return
    }
    match frame.plane_bytes(idx, 2147483647) {
      None => ()
      Some(buf) => {
        if buf.length() == 0 {
          return
        }
        let ptr = @FfmpegRuntime.wasm_alloc_bytes(buf)
        if ptr == 0 {
          frame_close_slot(id)
          @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
        }
        let crc = js_swr_call4(
          "mbt_wasm_frame_copy_plane_from",
          id,
          idx,
          ptr,
          buf.length(),
        )
        @FfmpegRuntime.wasm_free(ptr)
        if crc < 0 {
          frame_close_slot(id)
          @FfmpegRuntime.check(crc)
        }
      }
    }
  })
  id
}

///|
fn download_audio_frame(
  handle : Int32,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let nb = js_swr_call1("mbt_wasm_frame_nb_samples", handle)
  let fmt = js_swr_call1("mbt_wasm_frame_format", handle)
  let rate = js_swr_call1("mbt_wasm_frame_sample_rate", handle)
  let ch = js_swr_call1("mbt_wasm_frame_channels", handle)
  if nb >= 0 {
    dst.set_nb_samples(nb)
  }
  if fmt >= 0 {
    dst.set_format(fmt)
  }
  if rate >= 0 {
    dst.set_sample_rate(rate)
  }
  if ch > 0 {
    dst.set_channels(ch)
  }
  if !dst.has_plane(0) && dst.nb_samples() > 0 && dst.format() >= 0 {
    dst.get_buffer(0)
  }
  each_plane(fn(idx) raise @FfmpegRuntime.FFmpegError {
    if !dst.has_plane(idx) {
      return
    }
    let size = js_swr_call2("mbt_wasm_frame_plane_size", handle, idx)
    if size <= 0 {
      return
    }
    match dst.plane_bytes(idx, 2147483647) {
      None => ()
      Some(existing) => {
        let want = existing.length()
        if want <= 0 {
          return
        }
        let n = if size.to_int() < want { size.to_int() } else { want }
        let scratch = Bytes::make(n, b'\x00')
        let ptr = @FfmpegRuntime.wasm_alloc_bytes(scratch)
        if ptr == 0 {
          @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
        }
        let copied = js_swr_call4(
          "mbt_wasm_frame_copy_plane_to", handle, idx, ptr, n,
        )
        if copied < 0 {
          @FfmpegRuntime.wasm_free(ptr)
          @FfmpegRuntime.check(copied)
        }
        let out = @FfmpegRuntime.wasm_read_bytes(ptr, copied)
        @FfmpegRuntime.wasm_free(ptr)
        dst.copy_plane_from(idx, out)
      }
    }
  })
}

///|
fn adopt_last_frame() -> @AvUtil.Frame? raise @FfmpegRuntime.FFmpegError {
  let id = @FfmpegRuntime.wasm_call0("mbt_wasm_last_handle")
  if id <= 0 {
    return None
  }
  let frame = @AvUtil.Frame::new()
  errdefer {
    frame_close_slot(id)
    frame.close()
  }
  download_audio_frame(id, frame)
  frame_close_slot(id)
  Some(frame)
}

///|
fn bytes_concat(a : Bytes, b : Bytes) -> Bytes {
  Bytes::makei(a.length() + b.length(), fn(i) {
    if i < a.length() {
      a[i]
    } else {
      b[i - a.length()]
    }
  })
}

///|
fn plane_or_empty(frame : @AvUtil.Frame, idx : Int32) -> Bytes {
  match frame.plane_bytes(idx, 2147483647) {
    Some(b) => b
    None => Bytes::make(0, b'\x00')
  }
}

///|
fn concat_planes(frame : @AvUtil.Frame) -> Bytes {
  let mut out = plane_or_empty(frame, 0)
  out = bytes_concat(out, plane_or_empty(frame, 1))
  out = bytes_concat(out, plane_or_empty(frame, 2))
  out = bytes_concat(out, plane_or_empty(frame, 3))
  out = bytes_concat(out, plane_or_empty(frame, 4))
  out = bytes_concat(out, plane_or_empty(frame, 5))
  out = bytes_concat(out, plane_or_empty(frame, 6))
  out = bytes_concat(out, plane_or_empty(frame, 7))
  out
}

///|
pub fn Context::open(
  params : Params,
) -> Context raise @FfmpegRuntime.FFmpegError {
  if !params_are_valid(params) {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_wasm("SwResample::open")
  let id = js_swr_open(
    params.in_layout,
    params.in_fmt,
    params.in_rate,
    params.out_layout,
    params.out_fmt,
    params.out_rate,
  )
  if id <= 0 {
    if id < 0 {
      @FfmpegRuntime.check(id)
    }
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  { closed: false, handle: id, params, }
}

///|
pub fn Context::close(self : Context) -> Unit {
  swr_free_slot(self.handle)
  self.handle = 0
  self.closed = true
}

///|
pub fn Context::is_initialized(self : Context) -> Bool {
  !self.closed && self.handle > 0 && @FfmpegRuntime.is_wasm_ready()
}

///|
pub fn prepare_audio_frame(
  frame : @AvUtil.Frame,
  channel_layout : UInt64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_wasm("SwResample::prepare_audio_frame")
  if frame.is_closed() || channel_layout == 0UL {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let id = @FfmpegRuntime.wasm_call0("mbt_wasm_frame_new")
  if id <= 0 {
    if id < 0 {
      @FfmpegRuntime.check(id)
    }
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  errdefer frame_close_slot(id)
  let frc = js_swr_call2("mbt_wasm_frame_set_format", id, frame.format())
  let nrc = js_swr_call2(
    "mbt_wasm_frame_set_nb_samples",
    id,
    frame.nb_samples(),
  )
  let rrc = js_swr_call2(
    "mbt_wasm_frame_set_sample_rate",
    id,
    frame.sample_rate(),
  )
  if frc < 0 || nrc < 0 || rrc < 0 {
    let code = if frc < 0 { frc } else if nrc < 0 { nrc } else { rrc }
    @FfmpegRuntime.check(code)
  }
  let rc = js_swr_prepare(id, channel_layout)
  if rc < 0 {
    @FfmpegRuntime.check(rc)
  }
  let ch = channel_layout_nb_channels(channel_layout)
  frame.set_channels(ch)
  if !frame.has_plane(0) {
    frame.get_buffer(0)
  }
  download_audio_frame(id, frame)
  frame_close_slot(id)
}

///|
pub fn Context::convert(
  self : Context,
  input : @AvUtil.Frame,
) -> @AvUtil.Frame? raise @FfmpegRuntime.FFmpegError {
  require_open(self, "SwResample::convert")
  let src_h = upload_audio_frame(input)
  errdefer frame_close_slot(src_h)
  let rc = js_swr_call2("mbt_wasm_swresample_convert", self.handle, src_h)
  frame_close_slot(src_h)
  if rc < 0 {
    @FfmpegRuntime.check(rc)
  }
  adopt_last_frame()
}

///|
pub fn Context::convert_frame(
  self : Context,
  src : @AvUtil.Frame,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_open(self, "SwResample::convert_frame")
  let src_h = upload_audio_frame(src)
  errdefer frame_close_slot(src_h)
  let rc = js_swr_call2("mbt_wasm_swresample_convert", self.handle, src_h)
  frame_close_slot(src_h)
  if rc < 0 {
    @FfmpegRuntime.check(rc)
  }
  let out_h = @FfmpegRuntime.wasm_call0("mbt_wasm_last_handle")
  if out_h <= 0 {
    return
  }
  errdefer frame_close_slot(out_h)
  download_audio_frame(out_h, dst)
  frame_close_slot(out_h)
}

///|
pub fn Context::flush(
  self : Context,
  out : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  require_open(self, "SwResample::flush")
  let rc = js_swr_call1("mbt_wasm_swresample_flush", self.handle)
  if rc < 0 {
    @FfmpegRuntime.check(rc)
  }
  let out_h = @FfmpegRuntime.wasm_call0("mbt_wasm_last_handle")
  if out_h <= 0 {
    return
  }
  errdefer frame_close_slot(out_h)
  download_audio_frame(out_h, out)
  frame_close_slot(out_h)
}

///|
pub fn Context::get_delay(self : Context, base : Int64) -> Int64 {
  if self.closed || self.handle <= 0 || !@FfmpegRuntime.is_wasm_ready() {
    0L
  } else {
    js_swr_get_delay(self.handle, base)
  }
}

///|
pub fn Context::get_out_samples(
  self : Context,
  in_samples : Int32,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  require_open(self, "SwResample::get_out_samples")
  let bound = js_swr_call2(
    "mbt_wasm_swresample_get_out_samples",
    self.handle,
    in_samples,
  )
  if bound < 0 {
    raise @FfmpegRuntime.FFmpegError(
      code=bound,
      message=@FfmpegRuntime.error_message(bound),
    )
  }
  bound
}

///|
pub fn Context::convert_bytes(
  self : Context,
  src : Bytes,
  in_samples : Int32,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  if self.closed || in_samples < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  require_open(self, "SwResample::convert_bytes")
  let frame = @AvUtil.Frame::new()
  frame.set_nb_samples(in_samples)
  frame.set_format(self.params.in_fmt)
  frame.set_sample_rate(self.params.in_rate)
  frame.set_channels(channel_layout_nb_channels(self.params.in_layout))
  if in_samples > 0 {
    frame.get_buffer(0)
    if sample_fmt_is_planar(self.params.in_fmt) {
      let ch = channel_layout_nb_channels(self.params.in_layout)
      let bps = sample_fmt_bytes_per_sample(self.params.in_fmt)
      let plane_n = (in_samples * bps).to_int()
      fn copy_one(idx : Int32) raise @FfmpegRuntime.FFmpegError {
        if idx < ch {
          let start = idx.to_int() * plane_n
          if start + plane_n <= src.length() {
            let chunk = Bytes::makei(plane_n, fn(i) { src[start + i] })
            frame.copy_plane_from(idx, chunk)
          }
        }
      }
      copy_one(0)
      copy_one(1)
      copy_one(2)
      copy_one(3)
      copy_one(4)
      copy_one(5)
      copy_one(6)
      copy_one(7)
    } else {
      frame.copy_plane_from(0, src)
    }
  }
  match self.convert(frame) {
    None => {
      frame.close()
      Bytes::make(0, b'\x00')
    }
    Some(out) => {
      frame.close()
      let bytes = concat_planes(out)
      out.close()
      bytes
    }
  }
}
