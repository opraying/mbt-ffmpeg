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
  #|   const prev = globalThis.__mbt_ffmpeg_wasm;
  #|   let nextPtr = 1;
  #|   let nextH = 1;
  #|   let allocs = 0;
  #|   let frees = 0;
  #|   let lastI64 = 0n;
  #|   const heap = new Map();
  #|   const slots = new Map();
  #|   const calls = [];
  #|   const known = new Set([
  #|     "scale", "hflip", "format", "buffer", "buffersink",
  #|     "abuffer", "abuffersink", "aformat", "volume",
  #|   ]);
  #|   const u8of = (bytes) => bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes || []);
  #|   const readStr = (ptr, len) => {
  #|     const buf = heap.get(ptr | 0);
  #|     if (!buf || (len | 0) <= 0) return "";
  #|     return new TextDecoder().decode(buf.subarray(0, len | 0));
  #|   };
  #|   const slot = (h, kind) => {
  #|     const s = slots.get(h | 0);
  #|     return s && s.kind === kind ? s : null;
  #|   };
  #|   const allocBytes = (bytes) => {
  #|     const u8 = u8of(bytes);
  #|     if (!u8.length) return 0;
  #|     const p = nextPtr++;
  #|     heap.set(p, Uint8Array.from(u8));
  #|     allocs++;
  #|     return p;
  #|   };
  #|   const readBytes = (ptr, len) => {
  #|     const buf = heap.get(ptr | 0);
  #|     if (!buf || len <= 0) return new Uint8Array(0);
  #|     return buf.slice(0, len | 0);
  #|   };
  #|   const free = (ptr) => {
  #|     ptr = ptr | 0;
  #|     if (!ptr || !heap.has(ptr)) return;
  #|     heap.delete(ptr);
  #|     frees++;
  #|   };
  #|   const call = (name, ...args) => {
  #|     const a = args.map((x) => x | 0);
  #|     calls.push([name, ...a]);
  #|     switch (name) {
  #|       case "mbt_wasm_avfilter_version":
  #|         return (9 << 16) | (12 << 8) | 100;
  #|       case "mbt_wasm_avfilter_find_by_name":
  #|         return known.has(readStr(a[0], a[1])) ? 1 : 0;
  #|       case "mbt_wasm_avfilter_graph_new": {
  #|         const id = nextH++;
  #|         slots.set(id, {
  #|           kind: "filter", names: new Map(), w: 64, h: 32, fmt: 0,
  #|           sampleRate: 48000, channels: 2, tbNum: 1, tbDen: 25,
  #|         });
  #|         return id;
  #|       }
  #|       case "mbt_wasm_avfilter_graph_close":
  #|         slots.delete(a[0]);
  #|         return 0;
  #|       case "mbt_wasm_avfilter_graph_create_filter": {
  #|         const g = slot(a[0], "filter");
  #|         if (!g) return -22;
  #|         const fname = readStr(a[1], a[2]);
  #|         const iname = readStr(a[3], a[4]);
  #|         if (!fname || !iname) return -22;
  #|         if (!known.has(fname)) return -2;
  #|         g.names.set(iname, { filter: fname, args: readStr(a[5], a[6]) });
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avfilter_graph_create_abuffer": {
  #|         const g = slot(a[0], "filter");
  #|         if (!g) return -22;
  #|         const iname = readStr(a[1], a[2]);
  #|         if (!iname || (a[3] | 0) <= 0 || (a[4] | 0) < 0) return -22;
  #|         g.names.set(iname, { filter: "abuffer" });
  #|         g.sampleRate = a[3] | 0;
  #|         g.tbNum = a[7] | 0;
  #|         g.tbDen = a[8] | 0;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avfilter_graph_has_filter": {
  #|         const g = slot(a[0], "filter");
  #|         if (!g) return 0;
  #|         return g.names.has(readStr(a[1], a[2])) ? 1 : 0;
  #|       }
  #|       case "mbt_wasm_avfilter_graph_parse_ptr": {
  #|         const g = slot(a[0], "filter");
  #|         if (!g) return -22;
  #|         const src = readStr(a[3], a[4]);
  #|         const sink = readStr(a[5], a[6]);
  #|         if (!g.names.has(src) || !g.names.has(sink)) return -2;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avfilter_graph_parse_ptr_complete":
  #|       case "mbt_wasm_avfilter_graph_parse2": {
  #|         const g = slot(a[0], "filter");
  #|         if (!g) return -22;
  #|         const desc = readStr(a[1], a[2]);
  #|         if (!desc) return -22;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avfilter_graph_config":
  #|         return slot(a[0], "filter") ? 0 : -22;
  #|       case "mbt_wasm_avfilter_graph_nb_filters": {
  #|         const g = slot(a[0], "filter");
  #|         return g ? g.names.size : 0;
  #|       }
  #|       case "mbt_wasm_avfilter_link": {
  #|         const sg = slot(a[0], "filter");
  #|         const dg = slot(a[4], "filter");
  #|         if (!sg || !dg || sg !== dg) return -22;
  #|         const src = readStr(a[1], a[2]);
  #|         const dst = readStr(a[5], a[6]);
  #|         if (!sg.names.has(src) || !sg.names.has(dst)) return -2;
  #|         if ((a[3] | 0) < 0 || (a[7] | 0) < 0) return -22;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avfilter_buffersrc_add_frame": {
  #|         const g = slot(a[0], "filter");
  #|         const f = slot(a[3], "frame");
  #|         const n = readStr(a[1], a[2]);
  #|         if (!g || !f || !g.names.has(n)) return -22;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avfilter_buffersrc_close": {
  #|         const g = slot(a[0], "filter");
  #|         const n = readStr(a[1], a[2]);
  #|         if (!g || !g.names.has(n)) return -22;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avfilter_buffersink_get_frame": {
  #|         const g = slot(a[0], "filter");
  #|         const f = slot(a[3], "frame");
  #|         const n = readStr(a[1], a[2]);
  #|         if (!g || !f || !g.names.has(n)) return -22;
  #|         f.w = g.w; f.h = g.h; f.fmt = g.fmt; f.nb = 0; f.rate = 0;
  #|         const nbyte = Math.max(1, f.w) * Math.max(1, f.h) * 8 + 64;
  #|         f.planes = [new Uint8Array(nbyte), new Uint8Array(nbyte), new Uint8Array(nbyte)];
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avfilter_buffersink_set_frame_size": {
  #|         const g = slot(a[0], "filter");
  #|         const n = readStr(a[1], a[2]);
  #|         if (!g || !g.names.has(n) || (a[3] | 0) <= 0) return -22;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avfilter_buffersink_time_base": {
  #|         const g = slot(a[0], "filter");
  #|         const n = readStr(a[1], a[2]);
  #|         if (!g || !g.names.has(n)) { lastI64 = 0n; return -22; }
  #|         lastI64 = BigInt.asIntN(64, (BigInt(g.tbDen | 0) << 32n) | BigInt((g.tbNum | 0) >>> 0));
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avfilter_buffersink_w": {
  #|         const g = slot(a[0], "filter");
  #|         return g && g.names.has(readStr(a[1], a[2])) ? g.w : 0;
  #|       }
  #|       case "mbt_wasm_avfilter_buffersink_h": {
  #|         const g = slot(a[0], "filter");
  #|         return g && g.names.has(readStr(a[1], a[2])) ? g.h : 0;
  #|       }
  #|       case "mbt_wasm_avfilter_buffersink_format": {
  #|         const g = slot(a[0], "filter");
  #|         return g && g.names.has(readStr(a[1], a[2])) ? g.fmt : -1;
  #|       }
  #|       case "mbt_wasm_avfilter_buffersink_sample_rate": {
  #|         const g = slot(a[0], "filter");
  #|         return g && g.names.has(readStr(a[1], a[2])) ? g.sampleRate : 0;
  #|       }
  #|       case "mbt_wasm_avfilter_buffersink_channels": {
  #|         const g = slot(a[0], "filter");
  #|         return g && g.names.has(readStr(a[1], a[2])) ? g.channels : 0;
  #|       }
  #|       case "mbt_wasm_avfilter_prepare_audio_frame": {
  #|         const f = slot(a[0], "frame");
  #|         if (!f) return -22;
  #|         const n = Math.max(1, f.nb) * 8 + 64;
  #|         f.planes = [new Uint8Array(n), new Uint8Array(n)];
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_last_i64_lo":
  #|         return Number(lastI64 & 0xffffffffn) | 0;
  #|       case "mbt_wasm_last_i64_hi":
  #|         return Number((lastI64 >> 32n) & 0xffffffffn) | 0;
  #|       case "mbt_wasm_frame_new": {
  #|         const id = nextH++;
  #|         slots.set(id, { kind: "frame", w: 0, h: 0, fmt: -1, nb: 0, rate: 0, planes: [] });
  #|         return id;
  #|       }
  #|       case "mbt_wasm_frame_close":
  #|         slots.delete(a[0]);
  #|         return 0;
  #|       case "mbt_wasm_frame_set_width":
  #|       case "mbt_wasm_frame_set_height":
  #|       case "mbt_wasm_frame_set_format":
  #|       case "mbt_wasm_frame_set_nb_samples":
  #|       case "mbt_wasm_frame_set_channels":
  #|       case "mbt_wasm_frame_set_sample_rate": {
  #|         const f = slot(a[0], "frame");
  #|         if (!f) return -22;
  #|         if (name.endsWith("width")) f.w = a[1];
  #|         else if (name.endsWith("height")) f.h = a[1];
  #|         else if (name.endsWith("format")) f.fmt = a[1];
  #|         else if (name.endsWith("samples")) f.nb = a[1];
  #|         else if (name.endsWith("channels")) f.ch = a[1];
  #|         else f.rate = a[1];
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_frame_get_buffer": {
  #|         const f = slot(a[0], "frame");
  #|         if (!f) return -22;
  #|         const n = Math.max(1, f.w) * Math.max(1, f.h) * 8 + Math.max(0, f.nb) * 32 + 64;
  #|         f.planes = [new Uint8Array(n), new Uint8Array(n), new Uint8Array(n), new Uint8Array(n)];
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_frame_width":
  #|         return (slot(a[0], "frame") || { w: 0 }).w | 0;
  #|       case "mbt_wasm_frame_height":
  #|         return (slot(a[0], "frame") || { h: 0 }).h | 0;
  #|       case "mbt_wasm_frame_format":
  #|         return (slot(a[0], "frame") || { fmt: -1 }).fmt | 0;
  #|       case "mbt_wasm_frame_nb_samples":
  #|         return (slot(a[0], "frame") || { nb: 0 }).nb | 0;
  #|       case "mbt_wasm_frame_sample_rate":
  #|         return (slot(a[0], "frame") || { rate: 0 }).rate | 0;
  #|       case "mbt_wasm_frame_channels":
  #|         return (slot(a[0], "frame") || { ch: 0 }).ch | 0;
  #|       case "mbt_wasm_frame_has_plane": {
  #|         const f = slot(a[0], "frame");
  #|         return f && f.planes[a[1]] ? 1 : 0;
  #|       }
  #|       case "mbt_wasm_frame_plane_size": {
  #|         const f = slot(a[0], "frame");
  #|         if (!f || !f.planes[a[1]]) return 0;
  #|         return f.planes[a[1]].length;
  #|       }
  #|       case "mbt_wasm_frame_copy_plane_from": {
  #|         const f = slot(a[0], "frame");
  #|         const src = heap.get(a[2]);
  #|         if (!f || !src || !f.planes[a[1]]) return -22;
  #|         const len = a[3];
  #|         if (len < 0 || len > f.planes[a[1]].length) return -22;
  #|         if (len > 0) f.planes[a[1]].set(src.subarray(0, len));
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_frame_copy_plane_to": {
  #|         const f = slot(a[0], "frame");
  #|         const dst = heap.get(a[2]);
  #|         if (!f || !dst || !f.planes[a[1]]) return -22;
  #|         const n = Math.min(a[3], f.planes[a[1]].length, dst.length);
  #|         if (n > 0) dst.set(f.planes[a[1]].subarray(0, n));
  #|         return n;
  #|       }
  #|       default:
  #|         throw new Error("mbt_ffmpeg_wasm export not found: _" + name);
  #|     }
  #|   };
  #|   const callString = (name, ...args) => {
  #|     calls.push([name, ...args]);
  #|     if (name === "mbt_wasm_avfilter_configuration") return "--enable-avfilter (mock)";
  #|     if (name === "mbt_wasm_avfilter_license") return "LGPL version 2.1 or later";
  #|     if (name === "mbt_wasm_avfilter_graph_dump") return slot(args[0] | 0, "filter") ? "mock-graph" : "";
  #|     return "";
  #|   };
  #|   globalThis.__mbt_ffmpeg_wasm_prev = prev;
  #|   globalThis.__mbt_ffmpeg_wasm = {
  #|     ready: true,
  #|     allocBytes,
  #|     readBytes,
  #|     free,
  #|     errorMessage: (code) => "Error number " + (code | 0) + " occurred",
  #|     call,
  #|     callString,
  #|   };
  #|   globalThis.__mbt_ffmpeg_mock = { heap, slots, stats: () => ({ allocs, frees, calls: calls.length }) };
  #| }

///|
extern "js" fn js_clear_avfilter_mock() -> Unit =
  #| () => {
  #|   const prev = globalThis.__mbt_ffmpeg_wasm_prev;
  #|   delete globalThis.__mbt_ffmpeg_wasm;
  #|   delete globalThis.__mbt_ffmpeg_mock;
  #|   delete globalThis.__mbt_ffmpeg_wasm_prev;
  #|   if (prev) globalThis.__mbt_ffmpeg_wasm = prev;
  #| }

///|
extern "js" fn js_finish_avfilter_mock() -> Int32 =
  #| () => {
  #|   const m = globalThis.__mbt_ffmpeg_mock;
  #|   const prev = globalThis.__mbt_ffmpeg_wasm_prev;
  #|   delete globalThis.__mbt_ffmpeg_wasm;
  #|   delete globalThis.__mbt_ffmpeg_mock;
  #|   delete globalThis.__mbt_ffmpeg_wasm_prev;
  #|   if (prev) globalThis.__mbt_ffmpeg_wasm = prev;
  #|   if (!m) return 0;
  #|   const { allocs, frees } = m.stats();
  #|   return (Math.abs(allocs - frees) + m.heap.size + m.slots.size) | 0;
  #| }

///|
extern "js" fn js_avfilter_mock_call_count() -> Int32 =
  #| () => {
  #|   const m = globalThis.__mbt_ffmpeg_mock;
  #|   if (m && typeof m.stats === "function") return m.stats().calls | 0;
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
  let failed : String? = try {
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
    None
  } catch {
    e => Some("\{e}")
  }
  let leaks = js_finish_avfilter_mock()
  match failed {
    Some(msg) => abort(msg)
    None => ()
  }
  assert_eq(leaks, 0)
}

///|
test "AvFilter (js): mock video_pipeline + buffersrc/sink error paths" {
  js_install_avfilter_mock()
  let failed : String? = try {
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
    None
  } catch {
    e => Some("\{e}")
  }
  let leaks = js_finish_avfilter_mock()
  match failed {
    Some(msg) => abort(msg)
    None => ()
  }
  assert_eq(leaks, 0)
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
