///|
// Native backend for opraying/ffmpeg/AvFilter (libavfilter C glue).

///|
extern "C" fn avfilter_version() -> UInt32 = "avfilter_version"

///|
extern "C" fn mbt_avfilter_configuration_bytes() -> Bytes = "mbt_avfilter_configuration_bytes"

///|
extern "C" fn mbt_avfilter_license_bytes() -> Bytes = "mbt_avfilter_license_bytes"

///|
/// The `--prefix`/configure string FFmpeg was built with, as UTF-8 bytes.
pub fn configuration() -> Bytes {
  mbt_avfilter_configuration_bytes()
}

///|
/// libavfilter license string as UTF-8 bytes.
pub fn license() -> Bytes {
  mbt_avfilter_license_bytes()
}

///|
/// GC-tracked handle owning an `AVFilterGraph*`. Not `#external`: the
/// value is a MoonBit external-object payload and `#external` would
/// suppress the decref that runs the `avfilter_graph_free` finalizer.
pub type FilterGraph

///|
#external
priv type NullableFilterGraph

///|
#borrow(p)
extern "C" fn mbt_avfilter_graph_is_null(p : NullableFilterGraph) -> Int32 = "mbt_avfilter_graph_is_null"

///|
#borrow(p)
extern "C" fn mbt_avfilter_graph_assume(p : NullableFilterGraph) -> FilterGraph = "mbt_avfilter_graph_assume"

///|
fn adopt_filter_graph(p : NullableFilterGraph) -> FilterGraph? {
  if mbt_avfilter_graph_is_null(p) != 0 {
    None
  } else {
    Some(mbt_avfilter_graph_assume(p))
  }
}

///|
#borrow(errbuf)
extern "C" fn mbt_avfilter_graph_new(
  errbuf : FixedArray[Int32],
) -> NullableFilterGraph = "mbt_avfilter_graph_new"

///|
#borrow(graph)
extern "C" fn mbt_avfilter_graph_close(graph : FilterGraph) -> Unit = "mbt_avfilter_graph_close"

///|
#borrow(name, metabuf)
extern "C" fn mbt_avfilter_find_by_name(
  name : Bytes,
  metabuf : FixedArray[Int32],
) -> Bytes = "mbt_avfilter_find_by_name"

///|
#borrow(graph, filter_name, inst_name, args)
extern "C" fn mbt_avfilter_graph_create_filter(
  graph : FilterGraph,
  filter_name : Bytes,
  inst_name : Bytes,
  args : Bytes,
) -> Int32 = "mbt_avfilter_graph_create_filter"

///|
#borrow(graph, inst_name)
extern "C" fn mbt_avfilter_graph_create_abuffer(
  graph : FilterGraph,
  inst_name : Bytes,
  sample_rate : Int32,
  sample_fmt : Int32,
  layout_mask : UInt64,
  tb_num : Int32,
  tb_den : Int32,
) -> Int32 = "mbt_avfilter_graph_create_abuffer"

///|
#borrow(graph, name)
extern "C" fn mbt_avfilter_graph_has_filter(
  graph : FilterGraph,
  name : Bytes,
) -> Int32 = "mbt_avfilter_graph_has_filter"

///|
#borrow(graph, filters, src_name, sink_name)
extern "C" fn mbt_avfilter_graph_parse_ptr(
  graph : FilterGraph,
  filters : Bytes,
  src_name : Bytes,
  sink_name : Bytes,
) -> Int32 = "mbt_avfilter_graph_parse_ptr"

///|
#borrow(graph, filters)
extern "C" fn mbt_avfilter_graph_parse2(
  graph : FilterGraph,
  filters : Bytes,
) -> Int32 = "mbt_avfilter_graph_parse2"

///|
#borrow(graph, filters)
extern "C" fn mbt_avfilter_graph_parse_ptr_complete(
  graph : FilterGraph,
  filters : Bytes,
) -> Int32 = "mbt_avfilter_graph_parse_ptr_complete"

///|
#borrow(graph)
extern "C" fn mbt_avfilter_graph_config(graph : FilterGraph) -> Int32 = "mbt_avfilter_graph_config"

///|
#borrow(graph)
extern "C" fn mbt_avfilter_graph_dump(graph : FilterGraph) -> Bytes = "mbt_avfilter_graph_dump"

///|
#borrow(graph)
extern "C" fn mbt_avfilter_graph_nb_filters(graph : FilterGraph) -> Int32 = "mbt_avfilter_graph_nb_filters"

///|
#borrow(src_graph, src_name, dst_graph, dst_name)
extern "C" fn mbt_avfilter_link(
  src_graph : FilterGraph,
  src_name : Bytes,
  src_pad : Int32,
  dst_graph : FilterGraph,
  dst_name : Bytes,
  dst_pad : Int32,
) -> Int32 = "mbt_avfilter_link"

///|
#borrow(graph, name, frame)
extern "C" fn mbt_avfilter_buffersrc_add_frame(
  graph : FilterGraph,
  name : Bytes,
  frame : @AvUtil.Frame,
  flags : Int32,
) -> Int32 = "mbt_avfilter_buffersrc_add_frame"

///|
#borrow(graph, name)
extern "C" fn mbt_avfilter_buffersrc_close(
  graph : FilterGraph,
  name : Bytes,
) -> Int32 = "mbt_avfilter_buffersrc_close"

///|
#borrow(graph, name, frame)
extern "C" fn mbt_avfilter_buffersink_get_frame(
  graph : FilterGraph,
  name : Bytes,
  frame : @AvUtil.Frame,
) -> Int32 = "mbt_avfilter_buffersink_get_frame"

///|
#borrow(graph, name)
extern "C" fn mbt_avfilter_buffersink_set_frame_size(
  graph : FilterGraph,
  name : Bytes,
  size : Int32,
) -> Int32 = "mbt_avfilter_buffersink_set_frame_size"

///|
#borrow(graph, name, num_den)
extern "C" fn mbt_avfilter_buffersink_time_base(
  graph : FilterGraph,
  name : Bytes,
  num_den : FixedArray[Int32],
) -> Int32 = "mbt_avfilter_buffersink_time_base"

///|
#borrow(graph, name)
extern "C" fn mbt_avfilter_buffersink_w(
  graph : FilterGraph,
  name : Bytes,
) -> Int32 = "mbt_avfilter_buffersink_w"

///|
#borrow(graph, name)
extern "C" fn mbt_avfilter_buffersink_h(
  graph : FilterGraph,
  name : Bytes,
) -> Int32 = "mbt_avfilter_buffersink_h"

///|
#borrow(graph, name)
extern "C" fn mbt_avfilter_buffersink_format(
  graph : FilterGraph,
  name : Bytes,
) -> Int32 = "mbt_avfilter_buffersink_format"

///|
#borrow(graph, name)
extern "C" fn mbt_avfilter_buffersink_sample_rate(
  graph : FilterGraph,
  name : Bytes,
) -> Int32 = "mbt_avfilter_buffersink_sample_rate"

///|
#borrow(graph, name)
extern "C" fn mbt_avfilter_buffersink_channels(
  graph : FilterGraph,
  name : Bytes,
) -> Int32 = "mbt_avfilter_buffersink_channels"

///|
#borrow(frame)
extern "C" fn mbt_avfilter_prepare_audio_frame(
  frame : @AvUtil.Frame,
  layout_mask : UInt64,
) -> Int32 = "mbt_avfilter_prepare_audio_frame"

///|
/// Look up a registered filter by name (`avfilter_get_by_name`).
pub fn Filter::find_by_name(name : String) -> Filter? {
  if name.length() == 0 {
    return None
  }
  let metabuf : FixedArray[Int32] = FixedArray::make(4, 0)
  let desc = mbt_avfilter_find_by_name(@utf8.encode(name), metabuf)
  if metabuf[0] == 0 {
    None
  } else {
    Some(
      Filter::from_meta(
        name,
        @utf8.decode_lossy(desc),
        metabuf[1],
        metabuf[2],
        metabuf[3],
      ),
    )
  }
}

///|
/// Allocate an empty `AVFilterGraph` (`avfilter_graph_alloc`).
pub fn FilterGraph::new() -> FilterGraph raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  match adopt_filter_graph(mbt_avfilter_graph_new(errbuf)) {
    Some(graph) => graph
    None => {
      let code = if errbuf[0] == 0 { -12 } else { errbuf[0] }
      raise @FfmpegRuntime.FFmpegError(
        code~,
        message=@FfmpegRuntime.error_message(code),
      )
    }
  }
}

///|
/// Explicit, idempotent close (`avfilter_graph_free`). After `close`,
/// instance operations raise `FFmpegError(EINVAL)`.
pub fn FilterGraph::close(self : FilterGraph) -> Unit {
  mbt_avfilter_graph_close(self)
}

///|
/// `avfilter_graph_alloc_filter` + `avfilter_init_str`. `args` may be
/// empty (`NULL` is passed through to libavfilter).
pub fn FilterGraph::create_filter(
  self : FilterGraph,
  filter : Filter,
  name : String,
  args : String,
) -> FilterContext raise @FfmpegRuntime.FFmpegError {
  if name.length() == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(
    mbt_avfilter_graph_create_filter(
      self,
      @utf8.encode(filter.name()),
      @utf8.encode(name),
      @utf8.encode(args),
    ),
  )
  FilterContext::of(self, name)
}

///|
/// Create an `abuffer` source, portable across FFmpeg 6.1 (`channel_layout`)
/// and 7+ (`ch_layout`).
pub fn FilterGraph::create_abuffer(
  self : FilterGraph,
  name : String,
  sample_rate : Int32,
  sample_fmt : Int32,
  ch_layout : UInt64,
  time_base : @AvUtil.Rational,
) -> FilterContext raise @FfmpegRuntime.FFmpegError {
  if name.length() == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(
    mbt_avfilter_graph_create_abuffer(
      self,
      @utf8.encode(name),
      sample_rate,
      sample_fmt,
      ch_layout,
      time_base.num.to_int(),
      time_base.den.to_int(),
    ),
  )
  FilterContext::of(self, name)
}

///|
/// `avfilter_graph_get_filter` by instance name.
pub fn FilterGraph::get_filter(
  self : FilterGraph,
  name : String,
) -> FilterContext? {
  if name.length() == 0 {
    return None
  }
  if mbt_avfilter_graph_has_filter(self, @utf8.encode(name)) == 0 {
    None
  } else {
    Some(FilterContext::of(self, name))
  }
}

///|
/// `avfilter_graph_parse_ptr` connecting `src` (labelled by its instance
/// name, conventionally `"in"`) to `sink` (conventionally `"out"`)
/// around `filters` (e.g. `"scale=32:16,format=yuv420p"`).
pub fn FilterGraph::parse_ptr(
  self : FilterGraph,
  filters : String,
  src : FilterContext,
  sink : FilterContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if filters.length() == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(
    mbt_avfilter_graph_parse_ptr(
      self,
      @utf8.encode(filters),
      @utf8.encode(src.name()),
      @utf8.encode(sink.name()),
    ),
  )
}

///|
/// `avfilter_graph_parse_ptr` of a complete graph description (no
/// outstanding in/out pads).
pub fn FilterGraph::parse_ptr_complete(
  self : FilterGraph,
  filters : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if filters.length() == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(
    mbt_avfilter_graph_parse_ptr_complete(self, @utf8.encode(filters)),
  )
}

///|
/// `avfilter_graph_parse2`: add the described filters, leaving pads
/// unconnected for subsequent `link` / `get_filter` calls.
pub fn FilterGraph::parse2(
  self : FilterGraph,
  filters : String,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if filters.length() == 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(mbt_avfilter_graph_parse2(self, @utf8.encode(filters)))
}

///|
/// `avfilter_graph_config` — negotiate formats and open the graph.
pub fn FilterGraph::config(
  self : FilterGraph,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(mbt_avfilter_graph_config(self))
}

///|
/// `avfilter_graph_dump` as a MoonBit `String` (empty on a closed graph).
pub fn FilterGraph::dump(self : FilterGraph) -> String {
  @utf8.decode_lossy(mbt_avfilter_graph_dump(self))
}

///|
/// `AVFilterGraph.nb_filters` (0 on a closed graph).
pub fn FilterGraph::nb_filters(self : FilterGraph) -> Int32 {
  mbt_avfilter_graph_nb_filters(self)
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
  mbt_avfilter_link(src_graph, src_name, src_pad, dst_graph, dst_name, dst_pad)
}

///|
fn filter_buffersrc_add_frame(
  graph : FilterGraph,
  name : Bytes,
  frame : @AvUtil.Frame,
  flags : Int32,
) -> Int32 {
  mbt_avfilter_buffersrc_add_frame(graph, name, frame, flags)
}

///|
fn filter_buffersrc_close(graph : FilterGraph, name : Bytes) -> Int32 {
  mbt_avfilter_buffersrc_close(graph, name)
}

///|
fn filter_buffersink_get_frame(
  graph : FilterGraph,
  name : Bytes,
  frame : @AvUtil.Frame,
) -> Int32 {
  mbt_avfilter_buffersink_get_frame(graph, name, frame)
}

///|
fn filter_buffersink_set_frame_size(
  graph : FilterGraph,
  name : Bytes,
  size : Int32,
) -> Int32 {
  mbt_avfilter_buffersink_set_frame_size(graph, name, size)
}

///|
fn filter_buffersink_time_base(
  graph : FilterGraph,
  name : Bytes,
  num_den : FixedArray[Int32],
) -> Int32 {
  mbt_avfilter_buffersink_time_base(graph, name, num_den)
}

///|
fn filter_buffersink_w(graph : FilterGraph, name : Bytes) -> Int32 {
  mbt_avfilter_buffersink_w(graph, name)
}

///|
fn filter_buffersink_h(graph : FilterGraph, name : Bytes) -> Int32 {
  mbt_avfilter_buffersink_h(graph, name)
}

///|
fn filter_buffersink_format(graph : FilterGraph, name : Bytes) -> Int32 {
  mbt_avfilter_buffersink_format(graph, name)
}

///|
fn filter_buffersink_sample_rate(graph : FilterGraph, name : Bytes) -> Int32 {
  mbt_avfilter_buffersink_sample_rate(graph, name)
}

///|
fn filter_buffersink_channels(graph : FilterGraph, name : Bytes) -> Int32 {
  mbt_avfilter_buffersink_channels(graph, name)
}

///|
/// Attach `layout_mask` to `frame` and allocate zero-filled sample
/// buffers (`av_frame_get_buffer`). Set `nb_samples` / `format` /
/// `sample_rate` first. Raises `FFmpegError` on a closed frame or
/// libav failure.
pub fn prepare_audio_frame(
  frame : @AvUtil.Frame,
  layout_mask : UInt64,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if layout_mask == 0UL {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let rc = mbt_avfilter_prepare_audio_frame(frame, layout_mask)
  if rc < 0 {
    raise @FfmpegRuntime.FFmpegError(
      code=rc,
      message=@FfmpegRuntime.error_message(rc),
    )
  }
}
