///|
// port-status: accepted
//
// libavfilter (`opraying/ffmpeg/AvFilter`) — native + js shared surface.
//
// - **Overlay**: rust-ffmpeg `ffmpeg-next::filter` shape — `Filter`
//   lookup/metadata, owning `FilterGraph` (GC external object, Class-A
//   finalizer `avfilter_graph_free`, explicit idempotent `close()`),
//   borrowed `FilterContext` views (graph-owned; never freed on their
//   own), plus ergonomic `VideoFilterGraph` / `AudioFilterGraph`
//   pipelines that wire `buffer`/`abuffer` → filtergraph →
//   `buffersink`/`abuffersink`.
//
// No raw pointers in public signatures. Frames cross as `@AvUtil.Frame`.
// EOF / EAGAIN from buffersink are `ReceiveFrameOutcome` values, not
// raised errors.

///|
/// `LIBAVFILTER_VERSION_INT` of the linked (or Wasm) libavfilter.
pub fn version() -> UInt32 {
  avfilter_version()
}

///|
/// Major version component of `LIBAVFILTER_VERSION_INT`.
pub fn version_major() -> UInt32 {
  (avfilter_version() >> 16) & 0xFFU
}

///|
/// Minor version component of `LIBAVFILTER_VERSION_INT`.
pub fn version_minor() -> UInt32 {
  (avfilter_version() >> 8) & 0xFFU
}

///|
/// Micro version component of `LIBAVFILTER_VERSION_INT`.
pub fn version_micro() -> UInt32 {
  avfilter_version() & 0xFFU
}

///|
/// `configuration()` decoded as a MoonBit `String`.
pub fn configuration_string() -> String {
  @utf8.decode_lossy(configuration())
}

///|
/// `license()` decoded as a MoonBit `String`.
pub fn license_string() -> String {
  @utf8.decode_lossy(license())
}

///|
/// `error_message` passthrough (av_strerror lives in libavutil).
pub fn error_message(code : Int32) -> String {
  @FfmpegRuntime.error_message(code)
}

///|
/// `AVFILTER_FLAG_DYNAMIC_INPUTS` (1 << 0).
pub const FLAG_DYNAMIC_INPUTS : Int32 = 1

///|
/// `AVFILTER_FLAG_DYNAMIC_OUTPUTS` (1 << 1).
pub const FLAG_DYNAMIC_OUTPUTS : Int32 = 2

///|
/// `AVFILTER_FLAG_SLICE_THREADS` (1 << 2).
pub const FLAG_SLICE_THREADS : Int32 = 4

///|
/// `AVFILTER_FLAG_METADATA_ONLY` (1 << 3).
pub const FLAG_METADATA_ONLY : Int32 = 8

///|
/// `AVFILTER_FLAG_HWDEVICE` (1 << 4).
pub const FLAG_HWDEVICE : Int32 = 16

///|
/// `AVFILTER_FLAG_SUPPORT_TIMELINE_GENERIC` (1 << 16).
pub const FLAG_SUPPORT_TIMELINE_GENERIC : Int32 = 65536

///|
/// `AVFILTER_FLAG_SUPPORT_TIMELINE_INTERNAL` (1 << 17).
pub const FLAG_SUPPORT_TIMELINE_INTERNAL : Int32 = 131072

///|
/// `AVFILTER_FLAG_SUPPORT_TIMELINE` (generic | internal).
pub const FLAG_SUPPORT_TIMELINE : Int32 = 196608

///|
/// `AV_BUFFERSRC_FLAG_NO_CHECK_FORMAT` (1).
pub const BUFFERSRC_FLAG_NO_CHECK_FORMAT : Int32 = 1

///|
/// `AV_BUFFERSRC_FLAG_PUSH` (4).
pub const BUFFERSRC_FLAG_PUSH : Int32 = 4

///|
/// `AV_BUFFERSRC_FLAG_KEEP_REF` (8) — default for `buffersrc_add_frame`.
pub const BUFFERSRC_FLAG_KEEP_REF : Int32 = 8

///|
/// `AV_PIX_FMT_YUV420P` (0).
pub const PIX_FMT_YUV420P : Int32 = 0

///|
/// `AV_PIX_FMT_RGB24` (2).
pub const PIX_FMT_RGB24 : Int32 = 2

///|
/// `AV_SAMPLE_FMT_S16` (1).
pub const SAMPLE_FMT_S16 : Int32 = 1

///|
/// `AV_SAMPLE_FMT_FLT` (3).
pub const SAMPLE_FMT_FLT : Int32 = 3

///|
/// `AV_SAMPLE_FMT_FLTP` (8).
pub const SAMPLE_FMT_FLTP : Int32 = 8

///|
/// `AV_CH_LAYOUT_MONO` channel mask.
pub const CHANNEL_LAYOUT_MONO : UInt64 = 4UL

///|
/// `AV_CH_LAYOUT_STEREO` channel mask.
pub const CHANNEL_LAYOUT_STEREO : UInt64 = 3UL

///|
/// Outcome of one `av_buffersink_get_frame` attempt. `Eagain` and `Eof`
/// are VALUES, not errors; real failures raise `FFmpegError`.
pub(all) enum ReceiveFrameOutcome {
  Ready
  Eagain
  Eof
}

///|
/// Copied libavfilter metadata for a registered `AVFilter` (never an
/// owning handle — `const AVFilter*` is process-static).
pub struct Filter {
  priv name : String
  priv description : String
  priv num_inputs : Int32
  priv num_outputs : Int32
  priv flags : Int32
}

///|
fn Filter::from_meta(
  name : String,
  description : String,
  num_inputs : Int32,
  num_outputs : Int32,
  flags : Int32,
) -> Filter {
  { name, description, num_inputs, num_outputs, flags, }
}

///|
/// Filter short name (`AVFilter.name`).
pub fn Filter::name(self : Filter) -> String {
  self.name
}

///|
/// Filter description (`AVFilter.description`; empty when the C field is
/// NULL).
pub fn Filter::description(self : Filter) -> String {
  self.description
}

///|
/// Number of static input pads (`avfilter_filter_pad_count(filter, 0)`).
pub fn Filter::num_inputs(self : Filter) -> Int32 {
  self.num_inputs
}

///|
/// Number of static output pads (`avfilter_filter_pad_count(filter, 1)`).
pub fn Filter::num_outputs(self : Filter) -> Int32 {
  self.num_outputs
}

///|
/// `AVFILTER_FLAG_*` bitmask (`AVFilter.flags`).
pub fn Filter::flags(self : Filter) -> Int32 {
  self.flags
}

///|
/// Graph-owned filter instance. The `AVFilterContext*` is owned by
/// `graph`; dropping this view never frees the C object. The graph
/// handle is retained so the instance cannot outlive a GC'd graph.
pub struct FilterContext {
  priv graph : FilterGraph
  priv name : String
}

///|
fn FilterContext::of(graph : FilterGraph, name : String) -> FilterContext {
  { graph, name, }
}

///|
/// Instance name (`AVFilterContext.name`).
pub fn FilterContext::name(self : FilterContext) -> String {
  self.name
}

///|
/// Graph this instance belongs to.
pub fn FilterContext::graph(self : FilterContext) -> FilterGraph {
  self.graph
}

///|
/// `avfilter_link(self, src_pad, dst, dst_pad)`.
pub fn FilterContext::link(
  self : FilterContext,
  src_pad : Int32,
  dst : FilterContext,
  dst_pad : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if src_pad < 0 || dst_pad < 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(
    filter_link(
      self.graph,
      @utf8.encode(self.name),
      src_pad,
      dst.graph,
      @utf8.encode(dst.name),
      dst_pad,
    ),
  )
}

///|
/// `av_buffersrc_add_frame_flags` with `AV_BUFFERSRC_FLAG_KEEP_REF` so
/// `frame` remains usable. EOF flush is `buffersrc_close`.
pub fn FilterContext::buffersrc_add_frame(
  self : FilterContext,
  frame : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.buffersrc_add_frame_flags(frame, BUFFERSRC_FLAG_KEEP_REF)
}

///|
/// `av_buffersrc_add_frame_flags(ctx, frame, flags)`.
pub fn FilterContext::buffersrc_add_frame_flags(
  self : FilterContext,
  frame : @AvUtil.Frame,
  flags : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    filter_buffersrc_add_frame(
      self.graph,
      @utf8.encode(self.name),
      frame,
      flags,
    ),
  )
}

///|
/// Mark the buffersrc EOF (`av_buffersrc_close` with `AV_NOPTS_VALUE`).
pub fn FilterContext::buffersrc_close(
  self : FilterContext,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  @FfmpegRuntime.check(
    filter_buffersrc_close(self.graph, @utf8.encode(self.name)),
  )
}

///|
/// `av_buffersink_get_frame` into caller-owned `frame`. `Eagain`/`Eof`
/// are values; other negative codes raise `FFmpegError`.
pub fn FilterContext::buffersink_get_frame(
  self : FilterContext,
  frame : @AvUtil.Frame,
) -> ReceiveFrameOutcome raise @FfmpegRuntime.FFmpegError {
  let rc = filter_buffersink_get_frame(
    self.graph,
    @utf8.encode(self.name),
    frame,
  )
  if rc >= 0 {
    Ready
  } else if @FfmpegRuntime.is_again(rc) {
    Eagain
  } else if @FfmpegRuntime.is_eof(rc) {
    Eof
  } else {
    raise @FfmpegRuntime.FFmpegError(
      code=rc,
      message=@FfmpegRuntime.error_message(rc),
    )
  }
}

///|
/// `av_buffersink_set_frame_size` (audio sinks). `size` is samples per
/// channel; must be positive.
pub fn FilterContext::buffersink_set_frame_size(
  self : FilterContext,
  size : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if size <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  @FfmpegRuntime.check(
    filter_buffersink_set_frame_size(self.graph, @utf8.encode(self.name), size),
  )
}

///|
/// `av_buffersink_get_time_base`.
pub fn FilterContext::buffersink_get_time_base(
  self : FilterContext,
) -> @AvUtil.Rational {
  let num_den : FixedArray[Int32] = FixedArray::make(2, 0)
  ignore(
    filter_buffersink_time_base(self.graph, @utf8.encode(self.name), num_den),
  )
  @AvUtil.Rational::new(num_den[0].to_int64(), num_den[1].to_int64())
}

///|
/// `av_buffersink_get_w`.
pub fn FilterContext::buffersink_get_w(self : FilterContext) -> Int32 {
  filter_buffersink_w(self.graph, @utf8.encode(self.name))
}

///|
/// `av_buffersink_get_h`.
pub fn FilterContext::buffersink_get_h(self : FilterContext) -> Int32 {
  filter_buffersink_h(self.graph, @utf8.encode(self.name))
}

///|
/// `av_buffersink_get_format`.
pub fn FilterContext::buffersink_get_format(self : FilterContext) -> Int32 {
  filter_buffersink_format(self.graph, @utf8.encode(self.name))
}

///|
/// `av_buffersink_get_sample_rate`.
pub fn FilterContext::buffersink_get_sample_rate(self : FilterContext) -> Int32 {
  filter_buffersink_sample_rate(self.graph, @utf8.encode(self.name))
}

///|
/// Channel count via `av_buffersink_get_ch_layout` (6.1–9.x portable).
pub fn FilterContext::buffersink_get_channels(self : FilterContext) -> Int32 {
  filter_buffersink_channels(self.graph, @utf8.encode(self.name))
}

///|
/// Configured `buffer` → `filter_desc` → `buffersink` graph.
pub struct VideoFilterGraph {
  priv graph : FilterGraph
  priv src : FilterContext
  priv sink : FilterContext
}

///|
/// Configured `abuffer` → `filter_desc` → `abuffersink` graph.
pub struct AudioFilterGraph {
  priv graph : FilterGraph
  priv src : FilterContext
  priv sink : FilterContext
}

///|
fn require_filter(name : String) -> Filter raise @FfmpegRuntime.FFmpegError {
  match Filter::find_by_name(name) {
    Some(f) => f
    None => {
      let code = @FfmpegRuntime.averror_enoent()
      raise @FfmpegRuntime.FFmpegError(
        code~,
        message="Filter not found: \{name}",
      )
    }
  }
}

///|

///|
/// Wire `buffer` → `filter_desc` → `buffersink` and `config()` the graph.
/// `filter_desc` may be empty (direct link) or a chain such as
/// `"scale=32:16,hflip"` / `"scale=32:16,format=yuv420p"`.
pub fn video_pipeline(
  width : Int32,
  height : Int32,
  pix_fmt : Int32,
  time_base : @AvUtil.Rational,
  filter_desc : String,
) -> VideoFilterGraph raise @FfmpegRuntime.FFmpegError {
  FilterGraph::video_pipeline(width, height, pix_fmt, time_base, filter_desc)
}

///|
/// See `video_pipeline`.
pub fn FilterGraph::video_pipeline(
  width : Int32,
  height : Int32,
  pix_fmt : Int32,
  time_base : @AvUtil.Rational,
  filter_desc : String,
) -> VideoFilterGraph raise @FfmpegRuntime.FFmpegError {
  if width <= 0 || height <= 0 || pix_fmt < 0 || !time_base.is_valid() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let buffer = require_filter("buffer")
  let sinkf = require_filter("buffersink")
  let graph = FilterGraph::new()
  let args = "video_size=\{width}x\{height}:pix_fmt=\{pix_fmt}:time_base=\{time_base.num}/\{time_base.den}:pixel_aspect=1/1"
  let src = graph.create_filter(buffer, "in", args)
  let sink = graph.create_filter(sinkf, "out", "")
  if filter_desc.length() == 0 {
    src.link(0, sink, 0)
  } else {
    graph.parse_ptr(filter_desc, src, sink)
  }
  graph.config()
  { graph, src, sink, }
}

///|
/// Wire `abuffer` → `filter_desc` → `abuffersink` and `config()` the
/// graph. `filter_desc` may be empty (direct link) or a chain such as
/// `"aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo"`
/// / `"volume=0.5"`.
pub fn audio_pipeline(
  sample_rate : Int32,
  sample_fmt : Int32,
  ch_layout : UInt64,
  time_base : @AvUtil.Rational,
  filter_desc : String,
) -> AudioFilterGraph raise @FfmpegRuntime.FFmpegError {
  FilterGraph::audio_pipeline(
    sample_rate, sample_fmt, ch_layout, time_base, filter_desc,
  )
}

///|
/// See `audio_pipeline`.
pub fn FilterGraph::audio_pipeline(
  sample_rate : Int32,
  sample_fmt : Int32,
  ch_layout : UInt64,
  time_base : @AvUtil.Rational,
  filter_desc : String,
) -> AudioFilterGraph raise @FfmpegRuntime.FFmpegError {
  if sample_rate <= 0 ||
    sample_fmt < 0 ||
    ch_layout == 0UL ||
    !time_base.is_valid() {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let sinkf = require_filter("abuffersink")
  let graph = FilterGraph::new()
  let src = graph.create_abuffer(
    "in", sample_rate, sample_fmt, ch_layout, time_base,
  )
  let sink = graph.create_filter(sinkf, "out", "")
  if filter_desc.length() == 0 {
    src.link(0, sink, 0)
  } else {
    graph.parse_ptr(filter_desc, src, sink)
  }
  graph.config()
  { graph, src, sink, }
}

///|
pub fn VideoFilterGraph::graph(self : VideoFilterGraph) -> FilterGraph {
  self.graph
}

///|
pub fn VideoFilterGraph::src(self : VideoFilterGraph) -> FilterContext {
  self.src
}

///|
pub fn VideoFilterGraph::sink(self : VideoFilterGraph) -> FilterContext {
  self.sink
}

///|
pub fn VideoFilterGraph::add_frame(
  self : VideoFilterGraph,
  frame : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.src.buffersrc_add_frame(frame)
}

///|
pub fn VideoFilterGraph::add_frame_flags(
  self : VideoFilterGraph,
  frame : @AvUtil.Frame,
  flags : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.src.buffersrc_add_frame_flags(frame, flags)
}

///|
pub fn VideoFilterGraph::get_frame(
  self : VideoFilterGraph,
  frame : @AvUtil.Frame,
) -> ReceiveFrameOutcome raise @FfmpegRuntime.FFmpegError {
  self.sink.buffersink_get_frame(frame)
}

///|
pub fn VideoFilterGraph::flush(
  self : VideoFilterGraph,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.src.buffersrc_close()
}

///|
pub fn VideoFilterGraph::close(self : VideoFilterGraph) -> Unit {
  self.graph.close()
}

///|
pub fn VideoFilterGraph::width(self : VideoFilterGraph) -> Int32 {
  self.sink.buffersink_get_w()
}

///|
pub fn VideoFilterGraph::height(self : VideoFilterGraph) -> Int32 {
  self.sink.buffersink_get_h()
}

///|
pub fn VideoFilterGraph::format(self : VideoFilterGraph) -> Int32 {
  self.sink.buffersink_get_format()
}

///|
pub fn AudioFilterGraph::graph(self : AudioFilterGraph) -> FilterGraph {
  self.graph
}

///|
pub fn AudioFilterGraph::src(self : AudioFilterGraph) -> FilterContext {
  self.src
}

///|
pub fn AudioFilterGraph::sink(self : AudioFilterGraph) -> FilterContext {
  self.sink
}

///|
pub fn AudioFilterGraph::add_frame(
  self : AudioFilterGraph,
  frame : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.src.buffersrc_add_frame(frame)
}

///|
pub fn AudioFilterGraph::add_frame_flags(
  self : AudioFilterGraph,
  frame : @AvUtil.Frame,
  flags : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.src.buffersrc_add_frame_flags(frame, flags)
}

///|
pub fn AudioFilterGraph::get_frame(
  self : AudioFilterGraph,
  frame : @AvUtil.Frame,
) -> ReceiveFrameOutcome raise @FfmpegRuntime.FFmpegError {
  self.sink.buffersink_get_frame(frame)
}

///|
pub fn AudioFilterGraph::flush(
  self : AudioFilterGraph,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.src.buffersrc_close()
}

///|
pub fn AudioFilterGraph::close(self : AudioFilterGraph) -> Unit {
  self.graph.close()
}

///|
pub fn AudioFilterGraph::sample_rate(self : AudioFilterGraph) -> Int32 {
  self.sink.buffersink_get_sample_rate()
}

///|
pub fn AudioFilterGraph::format(self : AudioFilterGraph) -> Int32 {
  self.sink.buffersink_get_format()
}

///|
pub fn AudioFilterGraph::channels(self : AudioFilterGraph) -> Int32 {
  self.sink.buffersink_get_channels()
}
