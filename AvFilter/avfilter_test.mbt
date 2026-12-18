// port-status: accepted

///|
fn catch_err(
  f : () -> Unit raise @FfmpegRuntime.FFmpegError,
) -> @FfmpegRuntime.FFmpegError? {
  try {
    f()
    None
  } catch {
    e => Some(e)
  }
}

///|
test "AvFilter: version / configuration / license" {
  // libavfilter majors: 9 (FFmpeg 6.1) … 12+ (FFmpeg 9.x).
  assert_true(@AvFilter.version() != 0U)
  assert_true(@AvFilter.version_major() >= 8U)
  assert_eq(@AvFilter.version_major(), (@AvFilter.version() >> 16) & 0xFFU)
  assert_eq(@AvFilter.version_minor(), (@AvFilter.version() >> 8) & 0xFFU)
  assert_eq(@AvFilter.version_micro(), @AvFilter.version() & 0xFFU)
  assert_false(@AvFilter.configuration_string().is_empty())
  assert_false(@AvFilter.license_string().is_empty())
  assert_true(@AvFilter.configuration().length() > 0)
  assert_true(@AvFilter.license().length() > 0)
  assert_false(@AvFilter.error_message(-22).is_empty())
}

///|
test "AvFilter: Filter::find_by_name scale / abuffer / missing" {
  match @AvFilter.Filter::find_by_name("scale") {
    Some(f) => {
      assert_eq(f.name(), "scale")
      assert_false(f.description().is_empty())
      assert_eq(f.num_inputs(), 1)
      assert_eq(f.num_outputs(), 1)
      assert_true(
        (f.flags() & @AvFilter.FLAG_SLICE_THREADS) != 0 || f.flags() >= 0,
      )
    }
    None => abort("scale must be registered in libavfilter")
  }
  match @AvFilter.Filter::find_by_name("abuffer") {
    Some(f) => {
      assert_eq(f.name(), "abuffer")
      assert_eq(f.num_inputs(), 0)
      assert_eq(f.num_outputs(), 1)
    }
    None => abort("abuffer must be registered")
  }
  match @AvFilter.Filter::find_by_name("buffersink") {
    Some(f) => {
      assert_eq(f.num_inputs(), 1)
      assert_eq(f.num_outputs(), 0)
    }
    None => abort("buffersink must be registered")
  }
  match @AvFilter.Filter::find_by_name("this_filter_does_not_exist_zz") {
    None => ()
    Some(_) => abort("missing filter must be None")
  }
  match @AvFilter.Filter::find_by_name("") {
    None => ()
    Some(_) => abort("empty name must be None")
  }
}

///|
test "AvFilter: manual FilterGraph link + config + dump" {
  let buffer = match @AvFilter.Filter::find_by_name("buffer") {
    Some(f) => f
    None => abort("buffer")
  }
  let scale = match @AvFilter.Filter::find_by_name("scale") {
    Some(f) => f
    None => abort("scale")
  }
  let sinkf = match @AvFilter.Filter::find_by_name("buffersink") {
    Some(f) => f
    None => abort("buffersink")
  }
  let graph = @AvFilter.FilterGraph::new()
  let src = graph.create_filter(
    buffer, "in", "video_size=64x32:pix_fmt=0:time_base=1/25:pixel_aspect=1/1",
  )
  let sc = graph.create_filter(scale, "sc", "64:32")
  let sink = graph.create_filter(sinkf, "out", "")
  src.link(0, sc, 0)
  sc.link(0, sink, 0)
  graph.config()
  assert_true(graph.nb_filters() >= 3)
  let dumped = graph.dump()
  assert_true(dumped.length() > 0)
  match graph.get_filter("sc") {
    Some(got) => assert_eq(got.name(), "sc")
    None => abort("get_filter(sc)")
  }
  match graph.get_filter("missing") {
    None => ()
    Some(_) => abort("missing instance must be None")
  }
  graph.close()
  graph.close()
  match catch_err(() => ignore(graph.config())) {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("config on a closed graph must raise EINVAL")
  }
}

///|
test "AvFilter: parse2 inserts named filters" {
  let graph = @AvFilter.FilterGraph::new()
  graph.parse2("scale=32:16,format=yuv420p")
  assert_true(graph.nb_filters() >= 2)
  // avfilter_graph_dump is only safe after config() (unconnected pads
  // from parse2 crash in libavfilter 6.1).
  graph.close()
}

///|
test "AvFilter: video_pipeline scale+hflip transforms a real frame" {
  let tb = @AvUtil.Rational::new(1L, 25L)
  match
    catch_err(() => {
      let _ = @AvFilter.video_pipeline(
        0,
        32,
        @AvFilter.PIX_FMT_YUV420P,
        tb,
        "scale=32:16",
      )
    }) {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("zero width must raise EINVAL")
  }

  let pipe = @AvFilter.video_pipeline(
    64,
    32,
    @AvFilter.PIX_FMT_YUV420P,
    tb,
    "scale=32:16,hflip",
  )
  assert_eq(pipe.width(), 32)
  assert_eq(pipe.height(), 16)
  assert_eq(pipe.format(), @AvFilter.PIX_FMT_YUV420P)
  assert_eq(pipe.src().name(), "in")
  assert_eq(pipe.sink().name(), "out")

  let src = @AvUtil.Frame::new()
  src.set_width(64)
  src.set_height(32)
  src.set_format(@AvFilter.PIX_FMT_YUV420P)
  src.get_buffer(0)
  let ylen = 64 * 32
  let y = Bytes::makei(ylen, fn(i) {
    if i % 64 < 32 {
      b'\x10'
    } else {
      b'\xEF'
    }
  })
  src.copy_plane_from(0, y)

  pipe.add_frame(src)
  let dst = @AvUtil.Frame::new()
  match pipe.get_frame(dst) {
    @AvFilter.ReceiveFrameOutcome::Ready => {
      assert_eq(dst.width(), 32)
      assert_eq(dst.height(), 16)
      assert_eq(dst.format(), @AvFilter.PIX_FMT_YUV420P)
      assert_true(dst.has_plane(0))
      match dst.plane_bytes(0, 32) {
        Some(row) => {
          // After scale then hflip, the originally-bright right half
          // lands on the left.
          assert_true(row[0] > b'\x80')
          assert_true(row[31] < b'\x80')
        }
        None => abort("Y plane missing after scale+hflip")
      }
    }
    @AvFilter.ReceiveFrameOutcome::Eagain =>
      abort("expected a filtered video frame")
    @AvFilter.ReceiveFrameOutcome::Eof => abort("EOF before flush")
  }

  pipe.flush()
  let mut saw_eof = false
  let mut pulls = 0
  while pulls < 8 && !saw_eof {
    let extra = @AvUtil.Frame::new()
    match pipe.get_frame(extra) {
      @AvFilter.ReceiveFrameOutcome::Ready => extra.close()
      @AvFilter.ReceiveFrameOutcome::Eagain => extra.close()
      @AvFilter.ReceiveFrameOutcome::Eof => {
        saw_eof = true
        extra.close()
      }
    }
    pulls = pulls + 1
  }
  assert_true(saw_eof)
  pipe.close()
  src.close()
  dst.close()
}

///|
test "AvFilter: audio_pipeline aformat + volume on a real frame" {
  let tb = @AvUtil.Rational::new(1L, 48000L)
  match
    catch_err(() => {
      let _ = @AvFilter.audio_pipeline(
        0,
        @AvFilter.SAMPLE_FMT_FLTP,
        @AvFilter.CHANNEL_LAYOUT_STEREO,
        tb,
        "volume=0.5",
      )
    }) {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("zero sample rate must raise EINVAL")
  }

  let pipe = @AvFilter.audio_pipeline(
    48000,
    @AvFilter.SAMPLE_FMT_S16,
    @AvFilter.CHANNEL_LAYOUT_STEREO,
    tb,
    "aformat=sample_fmts=s16:sample_rates=44100:channel_layouts=mono",
  )
  assert_eq(pipe.sample_rate(), 44100)
  assert_eq(pipe.format(), @AvFilter.SAMPLE_FMT_S16)
  assert_eq(pipe.sink().buffersink_get_channels(), 1)
  assert_eq(pipe.channels(), 1)

  let src = @AvUtil.Frame::new()
  src.set_nb_samples(1024)
  src.set_format(@AvFilter.SAMPLE_FMT_S16)
  src.set_sample_rate(48000)
  @AvFilter.prepare_audio_frame(src, @AvFilter.CHANNEL_LAYOUT_STEREO)
  assert_eq(src.nb_samples(), 1024)
  let nbytes = 1024 * 2 * 2
  let payload = Bytes::makei(nbytes, fn(i) {
    if i % 2 == 0 {
      b'\x00'
    } else {
      b'\x20'
    }
  })
  src.copy_plane_from(0, payload)

  pipe.add_frame(src)
  let dst = @AvUtil.Frame::new()
  let mut got = false
  let mut pulls = 0
  while pulls < 8 && !got {
    match pipe.get_frame(dst) {
      @AvFilter.ReceiveFrameOutcome::Ready => {
        got = true
        assert_true(dst.nb_samples() > 0)
        assert_eq(dst.sample_rate(), 44100)
        assert_eq(dst.format(), @AvFilter.SAMPLE_FMT_S16)
        assert_true(dst.has_plane(0))
      }
      @AvFilter.ReceiveFrameOutcome::Eagain => ()
      @AvFilter.ReceiveFrameOutcome::Eof => abort("EOF before flush")
    }
    pulls = pulls + 1
  }
  if !got {
    pipe.flush()
    match pipe.get_frame(dst) {
      @AvFilter.ReceiveFrameOutcome::Ready => {
        got = true
        assert_true(dst.nb_samples() > 0)
      }
      @AvFilter.ReceiveFrameOutcome::Eagain => abort("no audio after flush")
      @AvFilter.ReceiveFrameOutcome::Eof => abort("EOF without audio")
    }
  }
  assert_true(got)
  pipe.flush()
  pipe.close()
  src.close()
  dst.close()

  // volume alone (format may become flt); still produces samples.
  let vpipe = @AvFilter.audio_pipeline(
    48000,
    @AvFilter.SAMPLE_FMT_S16,
    @AvFilter.CHANNEL_LAYOUT_MONO,
    tb,
    "volume=0.5",
  )
  let vsrc = @AvUtil.Frame::new()
  vsrc.set_nb_samples(512)
  vsrc.set_format(@AvFilter.SAMPLE_FMT_S16)
  vsrc.set_sample_rate(48000)
  @AvFilter.prepare_audio_frame(vsrc, @AvFilter.CHANNEL_LAYOUT_MONO)
  let vpayload = Bytes::makei(512 * 2, fn(i) {
    if i % 2 == 0 {
      b'\x00'
    } else {
      b'\x20'
    }
  })
  vsrc.copy_plane_from(0, vpayload)
  vpipe.add_frame(vsrc)
  let vdst = @AvUtil.Frame::new()
  let mut vgot = false
  let mut vp = 0
  while vp < 8 && !vgot {
    match vpipe.get_frame(vdst) {
      @AvFilter.ReceiveFrameOutcome::Ready => {
        vgot = true
        assert_true(vdst.nb_samples() > 0)
      }
      @AvFilter.ReceiveFrameOutcome::Eagain => ()
      @AvFilter.ReceiveFrameOutcome::Eof => abort("volume EOF before flush")
    }
    vp = vp + 1
  }
  if !vgot {
    vpipe.flush()
    match vpipe.get_frame(vdst) {
      @AvFilter.ReceiveFrameOutcome::Ready => {
        vgot = true
        assert_true(vdst.nb_samples() > 0)
      }
      @AvFilter.ReceiveFrameOutcome::Eagain =>
        abort("volume produced no samples")
      @AvFilter.ReceiveFrameOutcome::Eof => abort("volume EOF without samples")
    }
  }
  assert_true(vgot)
  vpipe.close()
  vsrc.close()
  vdst.close()
}

///|
test "AvFilter: buffersink EAGAIN before input and closed-graph errors" {
  let tb = @AvUtil.Rational::new(1L, 25L)
  let pipe = @AvFilter.video_pipeline(
    16,
    16,
    @AvFilter.PIX_FMT_YUV420P,
    tb,
    "format=yuv420p",
  )
  let empty = @AvUtil.Frame::new()
  match pipe.get_frame(empty) {
    @AvFilter.ReceiveFrameOutcome::Eagain => ()
    @AvFilter.ReceiveFrameOutcome::Ready =>
      abort("buffersink must not emit a frame before input")
    @AvFilter.ReceiveFrameOutcome::Eof => abort("EOF before any input")
  }
  empty.close()
  pipe.close()
  let closed_frame = @AvUtil.Frame::new()
  match catch_err(() => ignore(pipe.add_frame(closed_frame))) {
    Some(e) =>
      assert_true(
        e.kind() == @FfmpegRuntime.InvalidArg ||
        e.kind() == @FfmpegRuntime.NotFound,
      )
    None => abort("add_frame on a closed graph must fail")
  }
  closed_frame.close()
}

///|
test "AvFilter: FLAG constants match AVFILTER_FLAG_*" {
  assert_eq(@AvFilter.FLAG_DYNAMIC_INPUTS, 1)
  assert_eq(@AvFilter.FLAG_DYNAMIC_OUTPUTS, 2)
  assert_eq(@AvFilter.FLAG_SLICE_THREADS, 4)
  assert_eq(@AvFilter.FLAG_METADATA_ONLY, 8)
  assert_eq(@AvFilter.BUFFERSRC_FLAG_KEEP_REF, 8)
  assert_eq(@AvFilter.CHANNEL_LAYOUT_STEREO, 3UL)
  assert_eq(@AvFilter.CHANNEL_LAYOUT_MONO, 4UL)
}
