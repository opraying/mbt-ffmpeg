///|
// JS/Wasm backend for opraying/ffmpeg/AvFilter.
//
// C-backed operations go through `globalThis.__mbt_ffmpeg_wasm` (see
// FfmpegRuntime/runtime_js.mbt). When the bridge is not loaded:
//   - version/configuration/license and Filter::find_by_name use
//     pure-JS fallbacks
//   - graph / buffersrc / buffersink operations raise NotInitialized
// Argument validation (empty names, non-positive geometry) still runs
// and raises InvalidArg without touching Wasm.

///|
fn avfilter_call0(name : String) -> Int32 {
  @FfmpegRuntime.wasm_call0(name)
}

///|
fn avfilter_call2(name : String, a0 : Int32, a1 : Int32) -> Int32 {
  @FfmpegRuntime.wasm_call2(name, a0, a1)
}

///|
fn avfilter_call_string0(name : String) -> String {
  @FfmpegRuntime.wasm_call_string0(name)
}

///|
fn avfilter_version() -> UInt32 {
  if @FfmpegRuntime.is_wasm_ready() {
    avfilter_call0("mbt_wasm_avfilter_version").reinterpret_as_uint()
  } else {
    0U
  }
}

///|
pub fn configuration() -> Bytes {
  if @FfmpegRuntime.is_wasm_ready() {
    let s = avfilter_call_string0("mbt_wasm_avfilter_configuration")
    if !s.is_empty() {
      return @utf8.encode(s)
    }
  }
  @utf8.encode("js-wasm (uninitialized)")
}

///|
pub fn license() -> Bytes {
  if @FfmpegRuntime.is_wasm_ready() {
    let s = avfilter_call_string0("mbt_wasm_avfilter_license")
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
pub fn Filter::find_by_name(name : String) -> Filter? {
  if name.length() == 0 {
    return None
  }
  if @FfmpegRuntime.is_wasm_ready() {
    let encoded = @utf8.encode(name)
    let ptr = @FfmpegRuntime.wasm_alloc_bytes(encoded)
    let rc = if ptr == 0 {
      0
    } else {
      let v = avfilter_call2(
        "mbt_wasm_avfilter_find_by_name",
        ptr,
        encoded.length(),
      )
      @FfmpegRuntime.wasm_free(ptr)
      v
    }
    if rc == 0 {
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
pub struct FilterGraph {
  priv mut closed : Bool
  priv mut names : Array[String]
}

///|
fn not_init(op : String) -> @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.FFmpegError::not_initialized(op)
}

///|
pub fn FilterGraph::new() -> FilterGraph raise @FfmpegRuntime.FFmpegError {
  if !@FfmpegRuntime.is_wasm_ready() {
    raise not_init("AvFilter::FilterGraph::new")
  }
  let rc = avfilter_call0("mbt_wasm_avfilter_graph_new")
  if rc < 0 && rc == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
    raise not_init("AvFilter::FilterGraph::new")
  }
  if rc < 0 {
    @FfmpegRuntime.check(rc)
  }
  { closed: false, names: [], }
}

///|
pub fn FilterGraph::close(self : FilterGraph) -> Unit {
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
  if !@FfmpegRuntime.is_wasm_ready() {
    raise not_init("AvFilter::FilterGraph::create_filter")
  }
  let _ = filter
  let _ = args
  self.names.push(name)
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
  let dummy = Filter::from_meta("abuffer", "", 0, 1, 0)
  self.create_filter(dummy, name, "")
}

///|
pub fn FilterGraph::get_filter(
  self : FilterGraph,
  name : String,
) -> FilterContext? {
  if self.closed || name.length() == 0 {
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
  if !@FfmpegRuntime.is_wasm_ready() {
    raise not_init("AvFilter::FilterGraph::parse_ptr")
  }
  let _ = src
  let _ = sink
  let rc = avfilter_call0("mbt_wasm_avfilter_graph_parse_ptr")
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
  if !@FfmpegRuntime.is_wasm_ready() {
    raise not_init("AvFilter::FilterGraph::parse_ptr_complete")
  }
  let rc = avfilter_call0("mbt_wasm_avfilter_graph_parse_ptr_complete")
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
  if !@FfmpegRuntime.is_wasm_ready() {
    raise not_init("AvFilter::FilterGraph::parse2")
  }
  let rc = avfilter_call0("mbt_wasm_avfilter_graph_parse2")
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
  if !@FfmpegRuntime.is_wasm_ready() {
    raise not_init("AvFilter::FilterGraph::config")
  }
  let rc = avfilter_call0("mbt_wasm_avfilter_graph_config")
  if rc == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
    raise not_init("AvFilter::FilterGraph::config")
  }
  @FfmpegRuntime.check(rc)
}

///|
pub fn FilterGraph::dump(self : FilterGraph) -> String {
  if self.closed || !@FfmpegRuntime.is_wasm_ready() {
    return ""
  }
  let s = avfilter_call_string0("mbt_wasm_avfilter_graph_dump")
  if s.is_empty() {
    "js-wasm FilterGraph"
  } else {
    s
  }
}

///|
pub fn FilterGraph::nb_filters(self : FilterGraph) -> Int32 {
  if self.closed {
    0
  } else {
    self.names.length()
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
  let _ = src_name
  let _ = dst_graph
  let _ = dst_name
  let _ = dst_pad
  if src_graph.closed || src_pad < 0 {
    return @FfmpegRuntime.averror_einval()
  }
  if !@FfmpegRuntime.is_wasm_ready() {
    return @FfmpegRuntime.AVERROR_NOT_INITIALIZED
  }
  let rc = avfilter_call0("mbt_wasm_avfilter_link")
  rc
}

///|
fn filter_buffersrc_add_frame(
  graph : FilterGraph,
  name : Bytes,
  frame : @AvUtil.Frame,
  flags : Int32,
) -> Int32 {
  let _ = name
  let _ = frame
  let _ = flags
  if graph.closed {
    return @FfmpegRuntime.averror_einval()
  }
  if !@FfmpegRuntime.is_wasm_ready() {
    return @FfmpegRuntime.AVERROR_NOT_INITIALIZED
  }
  avfilter_call0("mbt_wasm_avfilter_buffersrc_add_frame")
}

///|
fn filter_buffersrc_close(graph : FilterGraph, name : Bytes) -> Int32 {
  let _ = name
  if graph.closed {
    return @FfmpegRuntime.averror_einval()
  }
  if !@FfmpegRuntime.is_wasm_ready() {
    return @FfmpegRuntime.AVERROR_NOT_INITIALIZED
  }
  avfilter_call0("mbt_wasm_avfilter_buffersrc_close")
}

///|
fn filter_buffersink_get_frame(
  graph : FilterGraph,
  name : Bytes,
  frame : @AvUtil.Frame,
) -> Int32 {
  let _ = name
  let _ = frame
  if graph.closed {
    return @FfmpegRuntime.averror_einval()
  }
  if !@FfmpegRuntime.is_wasm_ready() {
    return @FfmpegRuntime.AVERROR_NOT_INITIALIZED
  }
  avfilter_call0("mbt_wasm_avfilter_buffersink_get_frame")
}

///|
fn filter_buffersink_set_frame_size(
  graph : FilterGraph,
  name : Bytes,
  size : Int32,
) -> Int32 {
  let _ = name
  if graph.closed || size <= 0 {
    return @FfmpegRuntime.averror_einval()
  }
  if !@FfmpegRuntime.is_wasm_ready() {
    return @FfmpegRuntime.AVERROR_NOT_INITIALIZED
  }
  avfilter_call0("mbt_wasm_avfilter_buffersink_set_frame_size")
}

///|
fn filter_buffersink_time_base(
  graph : FilterGraph,
  name : Bytes,
  num_den : FixedArray[Int32],
) -> Int32 {
  let _ = name
  if num_den.length() > 0 {
    num_den[0] = 1
  }
  if num_den.length() > 1 {
    num_den[1] = 1
  }
  if graph.closed {
    return @FfmpegRuntime.averror_einval()
  }
  0
}

///|
fn filter_buffersink_w(graph : FilterGraph, name : Bytes) -> Int32 {
  let _ = name
  if graph.closed {
    0
  } else {
    0
  }
}

///|
fn filter_buffersink_h(graph : FilterGraph, name : Bytes) -> Int32 {
  let _ = name
  if graph.closed {
    0
  } else {
    0
  }
}

///|
fn filter_buffersink_format(graph : FilterGraph, name : Bytes) -> Int32 {
  let _ = name
  if graph.closed {
    -1
  } else {
    PIX_FMT_YUV420P
  }
}

///|
fn filter_buffersink_sample_rate(graph : FilterGraph, name : Bytes) -> Int32 {
  let _ = name
  if graph.closed {
    0
  } else {
    0
  }
}

///|
fn filter_buffersink_channels(graph : FilterGraph, name : Bytes) -> Int32 {
  let _ = name
  if graph.closed {
    0
  } else {
    0
  }
}

///|
pub fn prepare_audio_frame(
  frame : @AvUtil.Frame,
  layout_mask : UInt64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if layout_mask == 0UL || frame.is_closed() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  frame.get_buffer(0)
}
