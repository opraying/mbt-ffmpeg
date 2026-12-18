///|
// JS/Wasm backend for opraying/ffmpeg/AvFilter.
//
// Live graph / buffersrc / buffersink operations talk to
// `globalThis.__mbt_ffmpeg_wasm` (wasm/bridge.mjs) through the
// handle-table C-ABI in wasm/mbt_ffmpeg_wasm.c. Graph handles are
// positive int32 slots. Temporary Wasm buffers allocated via
// `allocBytes` are always `free`d. When the bridge is not ready:
//   - version/configuration/license and Filter::find_by_name use
//     pure-JS fallbacks
//   - graph / buffersrc / buffersink operations raise NotInitialized
// Argument validation (empty names, non-positive geometry) still runs
// and raises InvalidArg without touching Wasm.

///|
extern "js" fn js_avf_call3(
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
extern "js" fn js_avf_call4(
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
extern "js" fn js_avf_call5(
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
  #|   try { return b.call(name, a0 | 0, a1 | 0, a2 | 0, a3 | 0, a4 | 0) | 0; }
  #|   catch { return -1347179086; }
  #| }

///|
extern "js" fn js_avf_call7(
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
  #|   try {
  #|     return b.call(
  #|       name, a0 | 0, a1 | 0, a2 | 0, a3 | 0, a4 | 0, a5 | 0, a6 | 0,
  #|     ) | 0;
  #|   } catch { return -1347179086; }
  #| }

///|
extern "js" fn js_avf_call8(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  a4 : Int32,
  a5 : Int32,
  a6 : Int32,
  a7 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2, a3, a4, a5, a6, a7) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   try {
  #|     return b.call(
  #|       name, a0 | 0, a1 | 0, a2 | 0, a3 | 0, a4 | 0, a5 | 0, a6 | 0, a7 | 0,
  #|     ) | 0;
  #|   } catch { return -1347179086; }
  #| }

///|
extern "js" fn js_avf_call9(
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
) -> Int32 =
  #| (name, a0, a1, a2, a3, a4, a5, a6, a7, a8) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   try {
  #|     return b.call(
  #|       name,
  #|       a0 | 0, a1 | 0, a2 | 0, a3 | 0, a4 | 0,
  #|       a5 | 0, a6 | 0, a7 | 0, a8 | 0,
  #|     ) | 0;
  #|   } catch { return -1347179086; }
  #| }

///|
extern "js" fn js_avf_call_string1(name : String, a0 : Int32) -> String =
  #| (name, a0) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.callString !== "function") return "";
  #|   try { return String(b.callString(name, a0 | 0)); }
  #|   catch { return ""; }
  #| }

///|
extern "js" fn js_u64_lo(v : UInt64) -> Int32 =
  #| (v) => Number(BigInt(v) & 0xffffffffn) | 0

///|
extern "js" fn js_u64_hi(v : UInt64) -> Int32 =
  #| (v) => Number((BigInt(v) >> 32n) & 0xffffffffn) | 0

///|
fn avfilter_version() -> UInt32 {
  if @FfmpegRuntime.is_wasm_ready() {
    @FfmpegRuntime.wasm_call0("mbt_wasm_avfilter_version").reinterpret_as_uint()
  } else {
    0U
  }
}

///|
pub fn configuration() -> Bytes {
  if @FfmpegRuntime.is_wasm_ready() {
    let s = @FfmpegRuntime.wasm_call_string0("mbt_wasm_avfilter_configuration")
    if !s.is_empty() {
      return @utf8.encode(s)
    }
  }
  @utf8.encode("js-wasm (uninitialized)")
}

///|
pub fn license() -> Bytes {
  if @FfmpegRuntime.is_wasm_ready() {
    let s = @FfmpegRuntime.wasm_call_string0("mbt_wasm_avfilter_license")
    if !s.is_empty() {
      return @utf8.encode(s)
    }
  }
  @utf8.encode("js-wasm (uninitialized)")
}

///|
fn known_filter(name : String) -> Filter? {
  if name == "scale" {
    Some(
      Filter::from_meta(
        "scale",
        "Scale the input video size and/or convert the image format.",
        1,
        1,
        FLAG_SLICE_THREADS,
      ),
    )
  } else if name == "hflip" {
    Some(
      Filter::from_meta(
        "hflip",
        "Horizontally flip the input video.",
        1,
        1,
        FLAG_SLICE_THREADS,
      ),
    )
  } else if name == "format" {
    Some(
      Filter::from_meta(
        "format", "Convert the input video to one of the specified pixel formats.",
        1, 1, 0,
      ),
    )
  } else if name == "buffer" {
    Some(
      Filter::from_meta(
        "buffer", "Buffer video frames, and make them accessible to the filterchain.",
        0, 1, 0,
      ),
    )
  } else if name == "buffersink" {
    Some(
      Filter::from_meta(
        "buffersink", "Buffer video frames, and make them available to the end of the filter graph.",
        1, 0, 0,
      ),
    )
  } else if name == "abuffer" {
    Some(
      Filter::from_meta(
        "abuffer", "Buffer audio frames, and make them accessible to the filterchain.",
        0, 1, 0,
      ),
    )
  } else if name == "abuffersink" {
    Some(
      Filter::from_meta(
        "abuffersink", "Buffer audio frames, and make them available to the end of the filter graph.",
        1, 0, 0,
      ),
    )
  } else if name == "aformat" {
    Some(
      Filter::from_meta(
        "aformat", "Convert the input audio to one of the specified formats.", 1,
        1, 0,
      ),
    )
  } else if name == "volume" {
    Some(
      Filter::from_meta(
        "volume",
        "Change input volume.",
        1,
        1,
        FLAG_SUPPORT_TIMELINE_GENERIC,
      ),
    )
  } else {
    None
  }
}

///|
fn with_bytes(bytes : Bytes, f : (Int32, Int32) -> Int32) -> Int32 {
  if bytes.length() == 0 {
    return f(0, 0)
  }
  let ptr = @FfmpegRuntime.wasm_alloc_bytes(bytes)
  if ptr == 0 {
    return @FfmpegRuntime.averror_enomem()
  }
  let rc = f(ptr, bytes.length())
  @FfmpegRuntime.wasm_free(ptr)
  rc
}

///|
pub fn Filter::find_by_name(name : String) -> Filter? {
  if name.length() == 0 {
    return None
  }
  if @FfmpegRuntime.is_wasm_ready() {
    let encoded = @utf8.encode(name)
    let rc = with_bytes(encoded, fn(ptr, len) {
      @FfmpegRuntime.wasm_call2("mbt_wasm_avfilter_find_by_name", ptr, len)
    })
    if rc == 0 || rc == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
      return None
    }
    if rc < 0 {
      return None
    }
    match known_filter(name) {
      Some(f) => return Some(f)
      None => return Some(Filter::from_meta(name, "", 1, 1, 0))
    }
  }
  known_filter(name)
}

///|
/// JS-side graph handle. `handle` is the positive Wasm table slot from
/// `mbt_wasm_avfilter_graph_new` (0 = none). Instance names are mirrored
/// so `get_filter` still works if the C-ABI lookup is unavailable.
pub struct FilterGraph {
  priv mut closed : Bool
  priv mut handle : Int32
  priv mut names : Array[String]
}

///|
fn not_init(op : String) -> @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.FFmpegError::not_initialized(op)
}

///|
fn FilterGraph::graph_live(self : FilterGraph) -> Bool {
  !self.closed && self.handle > 0 && @FfmpegRuntime.is_wasm_ready()
}

///|
fn close_graph_slot(handle : Int32) -> Unit {
  if handle > 0 {
    ignore(@FfmpegRuntime.wasm_call1("mbt_wasm_avfilter_graph_close", handle))
  }
}

///|
fn close_frame_slot(handle : Int32) -> Unit {
  if handle > 0 {
    ignore(@FfmpegRuntime.wasm_call1("mbt_wasm_frame_close", handle))
  }
}

///|
fn FilterGraph::remember_name(self : FilterGraph, name : String) -> Unit {
  for n in self.names {
    if n == name {
      return
    }
  }
  self.names.push(name)
}

///|
pub fn FilterGraph::new() -> FilterGraph raise @FfmpegRuntime.FFmpegError {
  if !@FfmpegRuntime.is_wasm_ready() {
    raise not_init("AvFilter::FilterGraph::new")
  }
  let rc = @FfmpegRuntime.wasm_call0("mbt_wasm_avfilter_graph_new")
  if rc == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
    raise not_init("AvFilter::FilterGraph::new")
  }
  if rc <= 0 {
    let code = if rc < 0 { rc } else { @FfmpegRuntime.averror_enomem() }
    @FfmpegRuntime.check(code)
  }
  { closed: false, handle: rc, names: [], }
}

///|
pub fn FilterGraph::close(self : FilterGraph) -> Unit {
  close_graph_slot(self.handle)
  self.handle = 0
  self.closed = true
  self.names = []
}

///|
pub fn FilterGraph::create_filter(
  self : FilterGraph,
  filter : Filter,
  name : String,
  args : String,
) -> FilterContext raise @FfmpegRuntime.FFmpegError {
  if name.length() == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !@FfmpegRuntime.is_wasm_ready() || self.handle <= 0 {
    raise not_init("AvFilter::FilterGraph::create_filter")
  }
  let fname = @utf8.encode(filter.name())
  let iname = @utf8.encode(name)
  let astr = @utf8.encode(args)
  let rc = with_bytes(fname, fn(fptr, flen) {
    with_bytes(iname, fn(iptr, ilen) {
      with_bytes(astr, fn(aptr, alen) {
        js_avf_call7(
          "mbt_wasm_avfilter_graph_create_filter",
          self.handle,
          fptr,
          flen,
          iptr,
          ilen,
          aptr,
          alen,
        )
      })
    })
  })
  if rc == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
    raise not_init("AvFilter::FilterGraph::create_filter")
  }
  @FfmpegRuntime.check(rc)
  self.remember_name(name)
  FilterContext::of(self, name)
}

///|
pub fn FilterGraph::create_abuffer(
  self : FilterGraph,
  name : String,
  sample_rate : Int32,
  sample_fmt : Int32,
  ch_layout : UInt64,
  time_base : @AvUtil.Rational,
) -> FilterContext raise @FfmpegRuntime.FFmpegError {
  if name.length() == 0 ||
    sample_rate <= 0 ||
    sample_fmt < 0 ||
    ch_layout == 0UL ||
    !time_base.is_valid() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !@FfmpegRuntime.is_wasm_ready() || self.handle <= 0 {
    raise not_init("AvFilter::FilterGraph::create_abuffer")
  }
  let iname = @utf8.encode(name)
  let rc = with_bytes(iname, fn(ptr, len) {
    js_avf_call9(
      "mbt_wasm_avfilter_graph_create_abuffer",
      self.handle,
      ptr,
      len,
      sample_rate,
      sample_fmt,
      js_u64_lo(ch_layout),
      js_u64_hi(ch_layout),
      time_base.num.to_int(),
      time_base.den.to_int(),
    )
  })
  if rc == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
    raise not_init("AvFilter::FilterGraph::create_abuffer")
  }
  @FfmpegRuntime.check(rc)
  self.remember_name(name)
  FilterContext::of(self, name)
}

///|
pub fn FilterGraph::get_filter(
  self : FilterGraph,
  name : String,
) -> FilterContext? {
  if self.closed || name.length() == 0 {
    return None
  }
  if self.graph_live() {
    let encoded = @utf8.encode(name)
    let found = with_bytes(encoded, fn(ptr, len) {
      js_avf_call3("mbt_wasm_avfilter_graph_has_filter", self.handle, ptr, len)
    })
    if found > 0 {
      self.remember_name(name)
      return Some(FilterContext::of(self, name))
    }
    return None
  }
  for n in self.names {
    if n == name {
      return Some(FilterContext::of(self, name))
    }
  }
  None
}

///|
pub fn FilterGraph::parse_ptr(
  self : FilterGraph,
  filters : String,
  src : FilterContext,
  sink : FilterContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if filters.length() == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !@FfmpegRuntime.is_wasm_ready() || self.handle <= 0 {
    raise not_init("AvFilter::FilterGraph::parse_ptr")
  }
  let desc = @utf8.encode(filters)
  let srcb = @utf8.encode(src.name())
  let sinkb = @utf8.encode(sink.name())
  let rc = with_bytes(desc, fn(fptr, flen) {
    with_bytes(srcb, fn(sptr, slen) {
      with_bytes(sinkb, fn(kptr, klen) {
        js_avf_call7(
          "mbt_wasm_avfilter_graph_parse_ptr",
          self.handle,
          fptr,
          flen,
          sptr,
          slen,
          kptr,
          klen,
        )
      })
    })
  })
  if rc == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
    raise not_init("AvFilter::FilterGraph::parse_ptr")
  }
  @FfmpegRuntime.check(rc)
}

///|
pub fn FilterGraph::parse_ptr_complete(
  self : FilterGraph,
  filters : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if filters.length() == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !@FfmpegRuntime.is_wasm_ready() || self.handle <= 0 {
    raise not_init("AvFilter::FilterGraph::parse_ptr_complete")
  }
  let desc = @utf8.encode(filters)
  let rc = with_bytes(desc, fn(ptr, len) {
    js_avf_call3(
      "mbt_wasm_avfilter_graph_parse_ptr_complete",
      self.handle,
      ptr,
      len,
    )
  })
  if rc == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
    raise not_init("AvFilter::FilterGraph::parse_ptr_complete")
  }
  @FfmpegRuntime.check(rc)
}

///|
pub fn FilterGraph::parse2(
  self : FilterGraph,
  filters : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if filters.length() == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !@FfmpegRuntime.is_wasm_ready() || self.handle <= 0 {
    raise not_init("AvFilter::FilterGraph::parse2")
  }
  let desc = @utf8.encode(filters)
  let rc = with_bytes(desc, fn(ptr, len) {
    js_avf_call3("mbt_wasm_avfilter_graph_parse2", self.handle, ptr, len)
  })
  if rc == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
    raise not_init("AvFilter::FilterGraph::parse2")
  }
  @FfmpegRuntime.check(rc)
}

///|
pub fn FilterGraph::config(
  self : FilterGraph,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !@FfmpegRuntime.is_wasm_ready() || self.handle <= 0 {
    raise not_init("AvFilter::FilterGraph::config")
  }
  let rc = @FfmpegRuntime.wasm_call1(
    "mbt_wasm_avfilter_graph_config",
    self.handle,
  )
  if rc == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
    raise not_init("AvFilter::FilterGraph::config")
  }
  @FfmpegRuntime.check(rc)
}

///|
pub fn FilterGraph::dump(self : FilterGraph) -> String {
  if self.closed || !@FfmpegRuntime.is_wasm_ready() || self.handle <= 0 {
    return ""
  }
  let s = js_avf_call_string1("mbt_wasm_avfilter_graph_dump", self.handle)
  if s.is_empty() {
    "js-wasm FilterGraph"
  } else {
    s
  }
}

///|
pub fn FilterGraph::nb_filters(self : FilterGraph) -> Int32 {
  if self.closed {
    return 0
  }
  if @FfmpegRuntime.is_wasm_ready() && self.handle > 0 {
    let n = @FfmpegRuntime.wasm_call1(
      "mbt_wasm_avfilter_graph_nb_filters",
      self.handle,
    )
    if n >= 0 && n != @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
      return n
    }
  }
  self.names.length()
}

///|
fn upload_frame(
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
  ignore(
    @FfmpegRuntime.wasm_call2("mbt_wasm_frame_set_width", id, frame.width()),
  )
  ignore(
    @FfmpegRuntime.wasm_call2("mbt_wasm_frame_set_height", id, frame.height()),
  )
  ignore(
    @FfmpegRuntime.wasm_call2("mbt_wasm_frame_set_format", id, frame.format()),
  )
  ignore(
    @FfmpegRuntime.wasm_call2(
      "mbt_wasm_frame_set_nb_samples",
      id,
      frame.nb_samples(),
    ),
  )
  ignore(
    @FfmpegRuntime.wasm_call2(
      "mbt_wasm_frame_set_sample_rate",
      id,
      frame.sample_rate(),
    ),
  )
  if frame.channels() > 0 {
    ignore(
      @FfmpegRuntime.wasm_call2(
        "mbt_wasm_frame_set_channels",
        id,
        frame.channels(),
      ),
    )
  }
  let needs_buf = (frame.width() > 0 && frame.height() > 0) ||
    frame.nb_samples() > 0
  if needs_buf {
    let brc = @FfmpegRuntime.wasm_call2("mbt_wasm_frame_get_buffer", id, 0)
    if brc < 0 {
      close_frame_slot(id)
      @FfmpegRuntime.check(brc)
    }
  }
  for i in 0..<8 {
    if frame.has_plane(i) {
      match frame.plane_bytes(i, 2147483647) {
        Some(buf) =>
          if buf.length() > 0 {
            let ptr = @FfmpegRuntime.wasm_alloc_bytes(buf)
            if ptr == 0 {
              close_frame_slot(id)
              @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
            }
            let crc = js_avf_call4(
              "mbt_wasm_frame_copy_plane_from",
              id,
              i,
              ptr,
              buf.length(),
            )
            @FfmpegRuntime.wasm_free(ptr)
            if crc < 0 {
              close_frame_slot(id)
              @FfmpegRuntime.check(crc)
            }
          }
        None => ()
      }
    }
  }
  id
}

///|
fn download_into(
  handle : Int32,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if dst.is_closed() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let w = @FfmpegRuntime.wasm_call1("mbt_wasm_frame_width", handle)
  let h = @FfmpegRuntime.wasm_call1("mbt_wasm_frame_height", handle)
  let fmt = @FfmpegRuntime.wasm_call1("mbt_wasm_frame_format", handle)
  let ns = @FfmpegRuntime.wasm_call1("mbt_wasm_frame_nb_samples", handle)
  let sr = @FfmpegRuntime.wasm_call1("mbt_wasm_frame_sample_rate", handle)
  let ch = @FfmpegRuntime.wasm_call1("mbt_wasm_frame_channels", handle)
  dst.set_width(w)
  dst.set_height(h)
  dst.set_format(fmt)
  dst.set_nb_samples(ns)
  dst.set_sample_rate(sr)
  if ch > 0 {
    dst.set_channels(ch)
  }
  if (w > 0 && h > 0 && fmt != @AvUtil.PIX_FMT_NONE) || ns > 0 {
    dst.get_buffer(0)
  }
  for i in 0..<8 {
    if !dst.has_plane(i) {
      continue
    }
    if @FfmpegRuntime.wasm_call2("mbt_wasm_frame_has_plane", handle, i) == 0 {
      continue
    }
    let size = @FfmpegRuntime.wasm_call2("mbt_wasm_frame_plane_size", handle, i)
    if size <= 0 {
      continue
    }
    match dst.plane_bytes(i, 2147483647) {
      None => ()
      Some(existing) => {
        let want = existing.length()
        if want <= 0 {
          continue
        }
        let n = if size.to_int() < want { size.to_int() } else { want }
        let scratch = Bytes::make(n, b'\x00')
        let ptr = @FfmpegRuntime.wasm_alloc_bytes(scratch)
        if ptr == 0 {
          @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
        }
        let copied = js_avf_call4(
          "mbt_wasm_frame_copy_plane_to", handle, i, ptr, n,
        )
        if copied < 0 {
          @FfmpegRuntime.wasm_free(ptr)
          @FfmpegRuntime.check(copied)
        }
        let take = if copied > 0 { copied } else { n }
        let data = @FfmpegRuntime.wasm_read_bytes(ptr, take)
        @FfmpegRuntime.wasm_free(ptr)
        dst.copy_plane_from(i, data)
      }
    }
  }
}

///|
fn filter_link(
  src_graph : FilterGraph,
  src_name : Bytes,
  src_pad : Int32,
  dst_graph : FilterGraph,
  dst_name : Bytes,
  dst_pad : Int32,
) -> Int32 {
  if src_graph.closed || dst_graph.closed || src_pad < 0 || dst_pad < 0 {
    return @FfmpegRuntime.averror_einval()
  }
  if !@FfmpegRuntime.is_wasm_ready() ||
    src_graph.handle <= 0 ||
    dst_graph.handle <= 0 {
    return @FfmpegRuntime.AVERROR_NOT_INITIALIZED
  }
  with_bytes(src_name, fn(sptr, slen) {
    with_bytes(dst_name, fn(dptr, dlen) {
      js_avf_call8(
        "mbt_wasm_avfilter_link",
        src_graph.handle,
        sptr,
        slen,
        src_pad,
        dst_graph.handle,
        dptr,
        dlen,
        dst_pad,
      )
    })
  })
}

///|
fn filter_buffersrc_add_frame(
  graph : FilterGraph,
  name : Bytes,
  frame : @AvUtil.Frame,
  flags : Int32,
) -> Int32 {
  if graph.closed {
    return @FfmpegRuntime.averror_einval()
  }
  if !@FfmpegRuntime.is_wasm_ready() || graph.handle <= 0 {
    return @FfmpegRuntime.AVERROR_NOT_INITIALIZED
  }
  let fh = upload_frame_or_code(frame)
  if fh <= 0 {
    return fh
  }
  let rc = with_bytes(name, fn(ptr, len) {
    js_avf_call5(
      "mbt_wasm_avfilter_buffersrc_add_frame",
      graph.handle,
      ptr,
      len,
      fh,
      flags,
    )
  })
  close_frame_slot(fh)
  rc
}

///|
fn upload_frame_or_code(frame : @AvUtil.Frame) -> Int32 {
  upload_frame(frame) catch {
    e => e.code()
  }
}

///|
fn filter_buffersrc_close(graph : FilterGraph, name : Bytes) -> Int32 {
  if graph.closed {
    return @FfmpegRuntime.averror_einval()
  }
  if !@FfmpegRuntime.is_wasm_ready() || graph.handle <= 0 {
    return @FfmpegRuntime.AVERROR_NOT_INITIALIZED
  }
  with_bytes(name, fn(ptr, len) {
    js_avf_call3("mbt_wasm_avfilter_buffersrc_close", graph.handle, ptr, len)
  })
}

///|
fn filter_buffersink_get_frame(
  graph : FilterGraph,
  name : Bytes,
  frame : @AvUtil.Frame,
) -> Int32 {
  if graph.closed {
    return @FfmpegRuntime.averror_einval()
  }
  if !@FfmpegRuntime.is_wasm_ready() || graph.handle <= 0 {
    return @FfmpegRuntime.AVERROR_NOT_INITIALIZED
  }
  let fh = @FfmpegRuntime.wasm_call0("mbt_wasm_frame_new")
  if fh <= 0 {
    return if fh < 0 { fh } else { @FfmpegRuntime.averror_enomem() }
  }
  let rc = with_bytes(name, fn(ptr, len) {
    js_avf_call4(
      "mbt_wasm_avfilter_buffersink_get_frame",
      graph.handle,
      ptr,
      len,
      fh,
    )
  })
  if rc >= 0 {
    download_into(fh, frame) catch {
      e => {
        close_frame_slot(fh)
        return e.code()
      }
    }
  }
  close_frame_slot(fh)
  rc
}

///|
fn filter_buffersink_set_frame_size(
  graph : FilterGraph,
  name : Bytes,
  size : Int32,
) -> Int32 {
  if graph.closed || size <= 0 {
    return @FfmpegRuntime.averror_einval()
  }
  if !@FfmpegRuntime.is_wasm_ready() || graph.handle <= 0 {
    return @FfmpegRuntime.AVERROR_NOT_INITIALIZED
  }
  with_bytes(name, fn(ptr, len) {
    js_avf_call4(
      "mbt_wasm_avfilter_buffersink_set_frame_size",
      graph.handle,
      ptr,
      len,
      size,
    )
  })
}

///|
fn filter_buffersink_time_base(
  graph : FilterGraph,
  name : Bytes,
  num_den : FixedArray[Int32],
) -> Int32 {
  if graph.closed {
    return @FfmpegRuntime.averror_einval()
  }
  if !graph.graph_live() {
    if num_den.length() > 0 {
      num_den[0] = 1
    }
    if num_den.length() > 1 {
      num_den[1] = 1
    }
    return 0
  }
  let rc = with_bytes(name, fn(ptr, len) {
    js_avf_call3(
      "mbt_wasm_avfilter_buffersink_time_base",
      graph.handle,
      ptr,
      len,
    )
  })
  if rc >= 0 {
    if num_den.length() > 0 {
      num_den[0] = @FfmpegRuntime.wasm_call0("mbt_wasm_last_i64_lo")
    }
    if num_den.length() > 1 {
      num_den[1] = @FfmpegRuntime.wasm_call0("mbt_wasm_last_i64_hi")
    }
  }
  rc
}

///|
fn named_i32(
  graph : FilterGraph,
  name : Bytes,
  c_name : String,
  closed_value : Int32,
  fallback : Int32,
) -> Int32 {
  if graph.closed {
    return closed_value
  }
  if !graph.graph_live() {
    return fallback
  }
  with_bytes(name, fn(ptr, len) { js_avf_call3(c_name, graph.handle, ptr, len) })
}

///|
fn filter_buffersink_w(graph : FilterGraph, name : Bytes) -> Int32 {
  named_i32(graph, name, "mbt_wasm_avfilter_buffersink_w", 0, 0)
}

///|
fn filter_buffersink_h(graph : FilterGraph, name : Bytes) -> Int32 {
  named_i32(graph, name, "mbt_wasm_avfilter_buffersink_h", 0, 0)
}

///|
fn filter_buffersink_format(graph : FilterGraph, name : Bytes) -> Int32 {
  named_i32(
    graph,
    name,
    "mbt_wasm_avfilter_buffersink_format",
    -1,
    PIX_FMT_YUV420P,
  )
}

///|
fn filter_buffersink_sample_rate(graph : FilterGraph, name : Bytes) -> Int32 {
  named_i32(graph, name, "mbt_wasm_avfilter_buffersink_sample_rate", 0, 0)
}

///|
fn filter_buffersink_channels(graph : FilterGraph, name : Bytes) -> Int32 {
  named_i32(graph, name, "mbt_wasm_avfilter_buffersink_channels", 0, 0)
}

///|
pub fn prepare_audio_frame(
  frame : @AvUtil.Frame,
  layout_mask : UInt64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if layout_mask == 0UL || frame.is_closed() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if !@FfmpegRuntime.is_wasm_ready() {
    frame.get_buffer(0)
    return
  }
  let id = @FfmpegRuntime.wasm_call0("mbt_wasm_frame_new")
  if id <= 0 {
    if id < 0 {
      @FfmpegRuntime.check(id)
    }
    @FfmpegRuntime.check(@FfmpegRuntime.averror_enomem())
  }
  ignore(
    @FfmpegRuntime.wasm_call2("mbt_wasm_frame_set_format", id, frame.format()),
  )
  ignore(
    @FfmpegRuntime.wasm_call2(
      "mbt_wasm_frame_set_nb_samples",
      id,
      frame.nb_samples(),
    ),
  )
  ignore(
    @FfmpegRuntime.wasm_call2(
      "mbt_wasm_frame_set_sample_rate",
      id,
      frame.sample_rate(),
    ),
  )
  let rc = js_avf_call3(
    "mbt_wasm_avfilter_prepare_audio_frame",
    id,
    js_u64_lo(layout_mask),
    js_u64_hi(layout_mask),
  )
  errdefer close_frame_slot(id)
  if rc >= 0 {
    download_into(id, frame)
  }
  close_frame_slot(id)
  @FfmpegRuntime.check(rc)
}
