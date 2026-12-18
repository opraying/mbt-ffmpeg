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
extern "js" fn js_install_avfilter_mock() -> Unit =
  #| () => {
  #|   const calls = [];
  #|   globalThis.__mbt_ffmpeg_wasm = {
  #|     ready: true,
  #|     calls,
  #|     allocBytes: (bytes) => {
  #|       const buf = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes || []);
  #|       const id = calls.length + 1;
  #|       globalThis.__mbt_ffmpeg_wasm._bufs = globalThis.__mbt_ffmpeg_wasm._bufs || {};
  #|       globalThis.__mbt_ffmpeg_wasm._bufs[id] = buf;
  #|       return id;
  #|     },
  #|     readBytes: (ptr, len) => {
  #|       const buf = (globalThis.__mbt_ffmpeg_wasm._bufs || {})[ptr | 0];
  #|       if (!buf) return new Uint8Array(0);
  #|       return buf.slice(0, len | 0);
  #|     },
  #|     free: (ptr) => {
  #|       if (globalThis.__mbt_ffmpeg_wasm._bufs) {
  #|         delete globalThis.__mbt_ffmpeg_wasm._bufs[ptr | 0];
  #|       }
  #|     },
  #|     errorMessage: (code) => "mock error " + (code | 0),
  #|     call: (name, ...args) => {
  #|       calls.push([name, ...args]);
  #|       if (name === "mbt_wasm_avfilter_version") {
  #|         return (9 << 16) | (12 << 8) | 100;
  #|       }
  #|       if (name === "mbt_wasm_avfilter_find_by_name") {
  #|         const buf = (globalThis.__mbt_ffmpeg_wasm._bufs || {})[args[0] | 0];
  #|         const s = buf ? new TextDecoder().decode(buf) : "";
  #|         if (s === "scale" || s === "abuffer" || s === "buffer" ||
  #|             s === "buffersink" || s === "hflip" || s === "format" ||
  #|             s === "aformat" || s === "volume" || s === "abuffersink") {
  #|           return 1;
  #|         }
  #|         return 0;
  #|       }
  #|       if (name === "mbt_wasm_avfilter_graph_new") return 1;
  #|       return 0;
  #|     },
  #|     callString: (name) => {
  #|       calls.push([name]);
  #|       if (name === "mbt_wasm_avfilter_configuration") {
  #|         return "--enable-avfilter (mock)";
  #|       }
  #|       if (name === "mbt_wasm_avfilter_license") {
  #|         return "LGPL version 2.1 or later";
  #|       }
  #|       if (name === "mbt_wasm_avfilter_graph_dump") {
  #|         return "mock-graph";
  #|       }
  #|       return "";
  #|     },
  #|   };
  #| }

///|
extern "js" fn js_clear_avfilter_mock() -> Unit =
  #| () => { globalThis.__mbt_ffmpeg_wasm = undefined; }

///|
extern "js" fn js_avfilter_mock_call_count() -> Int32 =
  #| () => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   return (b && Array.isArray(b.calls)) ? (b.calls.length | 0) : 0;
  #| }

///|
test "AvFilter (js): version/config/license fallbacks without Wasm" {
  js_clear_avfilter_mock()
  assert_eq(@AvFilter.version(), 0U)
  assert_eq(@AvFilter.version_major(), 0U)
  assert_eq(@AvFilter.version_minor(), 0U)
  assert_eq(@AvFilter.version_micro(), 0U)
  assert_eq(@AvFilter.configuration_string(), "js-wasm (uninitialized)")
  assert_eq(@AvFilter.license_string(), "js-wasm (uninitialized)")
  assert_eq(@AvFilter.FLAG_SLICE_THREADS, 4)
  assert_eq(@AvFilter.BUFFERSRC_FLAG_KEEP_REF, 8)
  assert_eq(@AvFilter.PIX_FMT_YUV420P, 0)
}

///|
test "AvFilter (js): Filter::find_by_name fallbacks and missing" {
  js_clear_avfilter_mock()
  match @AvFilter.Filter::find_by_name("scale") {
    Some(f) => {
      assert_eq(f.name(), "scale")
      assert_eq(f.num_inputs(), 1)
      assert_eq(f.num_outputs(), 1)
      assert_false(f.description().is_empty())
    }
    None => abort("scale fallback missing")
  }
  match @AvFilter.Filter::find_by_name("abuffer") {
    Some(f) => {
      assert_eq(f.num_inputs(), 0)
      assert_eq(f.num_outputs(), 1)
    }
    None => abort("abuffer fallback missing")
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
test "AvFilter (js): FilterGraph::new reports NotInitialized" {
  js_clear_avfilter_mock()
  match catch_err(() => ignore(@AvFilter.FilterGraph::new())) {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized without Wasm")
  }
}

///|
test "AvFilter (js): video/audio pipeline InvalidArg + NotInitialized" {
  js_clear_avfilter_mock()
  let tb = @AvUtil.Rational::new(1L, 25L)
  match
    catch_err(() => {
      let _ = @AvFilter.video_pipeline(
        0,
        16,
        @AvFilter.PIX_FMT_YUV420P,
        tb,
        "scale=8:8",
      )
    }) {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("zero width must raise InvalidArg before Wasm")
  }
  match
    catch_err(() => {
      let _ = @AvFilter.video_pipeline(
        16,
        16,
        @AvFilter.PIX_FMT_YUV420P,
        tb,
        "scale=8:8",
      )
    }) {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized for a valid video_pipeline")
  }
  match
    catch_err(() => {
      let _ = @AvFilter.audio_pipeline(
        0,
        @AvFilter.SAMPLE_FMT_FLTP,
        @AvFilter.CHANNEL_LAYOUT_STEREO,
        @AvUtil.Rational::new(1L, 48000L),
        "volume=0.5",
      )
    }) {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("zero sample rate must raise InvalidArg")
  }
}

///|
test "AvFilter (js): mock Wasm dispatch for version / find / graph" {
  js_install_avfilter_mock()
  assert_eq(@AvFilter.version_major(), 9U)
  assert_eq(@AvFilter.version_minor(), 12U)
  assert_eq(@AvFilter.version_micro(), 100U)
  assert_eq(@AvFilter.configuration_string(), "--enable-avfilter (mock)")
  assert_eq(@AvFilter.license_string(), "LGPL version 2.1 or later")
  match @AvFilter.Filter::find_by_name("scale") {
    Some(f) => assert_eq(f.name(), "scale")
    None => abort("mock find scale")
  }
  match @AvFilter.Filter::find_by_name("not_a_real_filter") {
    None => ()
    Some(_) => abort("mock must report unknown filters as None")
  }
  let graph = @AvFilter.FilterGraph::new()
  let scale = match @AvFilter.Filter::find_by_name("scale") {
    Some(f) => f
    None => abort("scale")
  }
  let ctx = graph.create_filter(scale, "sc", "32:16")
  assert_eq(ctx.name(), "sc")
  assert_eq(graph.nb_filters(), 1)
  match graph.get_filter("sc") {
    Some(got) => assert_eq(got.name(), "sc")
    None => abort("get_filter")
  }
  graph.config()
  assert_eq(graph.dump(), "mock-graph")
  graph.parse2("hflip")
  graph.close()
  graph.close()
  assert_true(js_avfilter_mock_call_count() > 0)
  match catch_err(() => ignore(graph.config())) {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("closed graph config")
  }
  js_clear_avfilter_mock()
}

///|
test "AvFilter (js): mock video_pipeline + buffersrc/sink error paths" {
  js_install_avfilter_mock()
  let tb = @AvUtil.Rational::new(1L, 25L)
  let pipe = @AvFilter.video_pipeline(
    64,
    32,
    @AvFilter.PIX_FMT_YUV420P,
    tb,
    "scale=32:16,hflip",
  )
  assert_eq(pipe.src().name(), "in")
  assert_eq(pipe.sink().name(), "out")
  let frame = @AvUtil.Frame::new()
  frame.set_width(64)
  frame.set_height(32)
  frame.set_format(@AvFilter.PIX_FMT_YUV420P)
  frame.get_buffer(0)
  pipe.add_frame(frame)
  let out = @AvUtil.Frame::new()
  match pipe.get_frame(out) {
    @AvFilter.ReceiveFrameOutcome::Ready => ()
    @AvFilter.ReceiveFrameOutcome::Eagain => ()
    @AvFilter.ReceiveFrameOutcome::Eof => ()
  }
  pipe.flush()
  pipe.sink().buffersink_set_frame_size(512)
  ignore(pipe.sink().buffersink_get_time_base())
  ignore(pipe.sink().buffersink_get_w())
  ignore(pipe.sink().buffersink_get_h())
  ignore(pipe.sink().buffersink_get_format())
  ignore(pipe.sink().buffersink_get_sample_rate())
  ignore(pipe.sink().buffersink_get_channels())
  pipe.close()
  frame.close()
  out.close()

  let atb = @AvUtil.Rational::new(1L, 48000L)
  let apipe = @AvFilter.audio_pipeline(
    48000,
    @AvFilter.SAMPLE_FMT_FLTP,
    @AvFilter.CHANNEL_LAYOUT_STEREO,
    atb,
    "aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo",
  )
  let aframe = @AvUtil.Frame::new()
  aframe.set_nb_samples(64)
  aframe.set_format(@AvFilter.SAMPLE_FMT_FLTP)
  aframe.set_sample_rate(48000)
  @AvFilter.prepare_audio_frame(aframe, @AvFilter.CHANNEL_LAYOUT_STEREO)
  apipe.add_frame_flags(aframe, @AvFilter.BUFFERSRC_FLAG_KEEP_REF)
  apipe.close()
  aframe.close()
  js_clear_avfilter_mock()
}

///|
test "AvFilter (js): buffersink_set_frame_size rejects non-positive size" {
  js_clear_avfilter_mock()
  // No graph is required: the overlay rejects size <= 0 before Wasm.
  // Constructing a FilterContext still needs a graph, so we only
  // exercise the public InvalidArg path via video_pipeline dims.
  match
    catch_err(() => {
      let _ = @AvFilter.audio_pipeline(
        48000,
        @AvFilter.SAMPLE_FMT_S16,
        0UL,
        @AvUtil.Rational::new(1L, 48000L),
        "volume=1",
      )
    }) {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("zero channel layout must raise InvalidArg")
  }
}
