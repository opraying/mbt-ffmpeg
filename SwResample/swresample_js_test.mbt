// port-status: accepted

///|
test "SwResample (js): sample-format and channel-layout helpers" {
  assert_eq(@SwResample.SAMPLE_FMT_U8, 0)
  assert_eq(@SwResample.SAMPLE_FMT_S16, 1)
  assert_eq(@SwResample.SAMPLE_FMT_FLT, 3)
  assert_eq(@SwResample.SAMPLE_FMT_DBL, 4)
  assert_eq(@SwResample.SAMPLE_FMT_U8P, 5)
  assert_eq(@SwResample.SAMPLE_FMT_S16P, 6)
  assert_eq(@SwResample.SAMPLE_FMT_FLTP, 8)
  assert_eq(@SwResample.SAMPLE_FMT_DBLP, 9)
  assert_true(@SwResample.sample_fmt_is_planar(@SwResample.SAMPLE_FMT_FLTP))
  assert_false(@SwResample.sample_fmt_is_planar(@SwResample.SAMPLE_FMT_S16))
  assert_eq(
    @SwResample.sample_fmt_bytes_per_sample(@SwResample.SAMPLE_FMT_S16),
    2,
  )
  assert_eq(
    @SwResample.sample_fmt_packed(@SwResample.SAMPLE_FMT_S16P),
    @SwResample.SAMPLE_FMT_S16,
  )
  assert_eq(
    @SwResample.sample_fmt_planar(@SwResample.SAMPLE_FMT_FLT),
    @SwResample.SAMPLE_FMT_FLTP,
  )
  assert_eq(@SwResample.sample_fmt_name(@SwResample.SAMPLE_FMT_U8P), "u8p")
  assert_eq(
    @SwResample.channel_layout_nb_channels(@SwResample.CHANNEL_LAYOUT_MONO),
    1,
  )
  assert_eq(
    @SwResample.channel_layout_nb_channels(@SwResample.CHANNEL_LAYOUT_STEREO),
    2,
  )
  assert_eq(
    @SwResample.channel_layout_nb_channels(@SwResample.CHANNEL_LAYOUT_5POINT1),
    6,
  )
  assert_eq(@SwResample.pcm_buffer_size(@SwResample.SAMPLE_FMT_S16, 10, 2), 40)
  assert_eq(@SwResample.version_major(), 0U)
  assert_eq(@SwResample.configuration_string(), "js-wasm (uninitialized)")
}

///|
test "SwResample (js): open reports NotInitialized when Wasm not loaded" {
  let params = @SwResample.Params::new(
    @SwResample.CHANNEL_LAYOUT_MONO,
    @SwResample.SAMPLE_FMT_S16,
    44100,
    @SwResample.CHANNEL_LAYOUT_STEREO,
    @SwResample.SAMPLE_FMT_FLTP,
    48000,
  )
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @SwResample.open(params)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized error on uninitialized js-wasm")
  }
}

///|
test "SwResample (js): invalid open params raise EINVAL without Wasm" {
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @SwResample.open(
      @SwResample.Params::new(
        @SwResample.CHANNEL_LAYOUT_MONO,
        @SwResample.SAMPLE_FMT_S16,
        0,
        @SwResample.CHANNEL_LAYOUT_MONO,
        @SwResample.SAMPLE_FMT_S16,
        48000,
      ),
    )
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("zero sample rate must raise EINVAL on js")
  }
}

///|
test "SwResample (js): prepare_audio_frame reports NotInitialized" {
  let frame = @AvUtil.Frame::new()
  frame.set_nb_samples(64)
  frame.set_format(@SwResample.SAMPLE_FMT_S16)
  frame.set_sample_rate(48000)
  let err : @FfmpegRuntime.FFmpegError? = try {
    @SwResample.prepare_audio_frame(frame, @SwResample.CHANNEL_LAYOUT_MONO)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized for prepare_audio_frame")
  }
  frame.close()
}

///|
extern "js" fn js_install_swr_mock() -> Unit =
  #| () => {
  #|   let nextPtr = 1;
  #|   let nextH = 1;
  #|   let allocs = 0;
  #|   let frees = 0;
  #|   let lastHandle = 0;
  #|   let lastI64 = 0n;
  #|   const heap = new Map();
  #|   const slots = new Map();
  #|   const u8of = (bytes) => bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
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
  #|   const frameBuf = (f) => {
  #|     const n = Math.max(1, f.nb) * 32 + 64;
  #|     f.planes = [new Uint8Array(n), new Uint8Array(n), new Uint8Array(n), new Uint8Array(n)];
  #|   };
  #|   const call = (name, ...args) => {
  #|     const a = args.map((x) => x | 0);
  #|     switch (name) {
  #|       case "mbt_wasm_swresample_version":
  #|         return (5 << 16) | (1 << 8) | 100;
  #|       case "mbt_wasm_last_handle":
  #|         return lastHandle;
  #|       case "mbt_wasm_last_i64_lo":
  #|         return Number(lastI64 & 0xffffffffn) | 0;
  #|       case "mbt_wasm_last_i64_hi":
  #|         return Number((lastI64 >> 32n) & 0xffffffffn) | 0;
  #|       case "mbt_wasm_swresample_open": {
  #|         const in_fmt = a[2], in_rate = a[3], out_fmt = a[6], out_rate = a[7];
  #|         if (in_fmt < 0 || out_fmt < 0 || in_rate <= 0 || out_rate <= 0) return -22;
  #|         const id = nextH++;
  #|         slots.set(id, { kind: "swr", in_fmt, out_fmt, in_rate, out_rate });
  #|         return id;
  #|       }
  #|       case "mbt_wasm_swresample_free": {
  #|         slots.delete(a[0]);
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_swresample_get_out_samples": {
  #|         if (!slot(a[0], "swr")) return -22;
  #|         return a[1] < 0 ? -22 : a[1];
  #|       }
  #|       case "mbt_wasm_swresample_get_delay": {
  #|         if (!slot(a[0], "swr")) return -22;
  #|         lastI64 = 0n;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_swresample_convert": {
  #|         const hs = slot(a[0], "swr");
  #|         const fs = slot(a[1], "frame");
  #|         lastHandle = 0;
  #|         if (!hs || !fs) return -22;
  #|         const id = nextH++;
  #|         const out = { kind: "frame", w: 0, h: 0, fmt: hs.out_fmt, nb: fs.nb, rate: hs.out_rate, planes: [] };
  #|         frameBuf(out);
  #|         slots.set(id, out);
  #|         lastHandle = id;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_swresample_flush": {
  #|         if (!slot(a[0], "swr")) return -22;
  #|         lastHandle = 0;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_swresample_prepare_audio_frame": {
  #|         const f = slot(a[0], "frame");
  #|         if (!f) return -22;
  #|         frameBuf(f);
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_frame_new": {
  #|         const id = nextH++;
  #|         slots.set(id, { kind: "frame", w: 0, h: 0, fmt: -1, nb: 0, rate: 0, planes: [] });
  #|         return id;
  #|       }
  #|       case "mbt_wasm_frame_close": {
  #|         slots.delete(a[0]);
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_frame_nb_samples":
  #|       case "mbt_wasm_frame_format":
  #|       case "mbt_wasm_frame_sample_rate": {
  #|         const f = slot(a[0], "frame");
  #|         if (!f) return -22;
  #|         if (name.endsWith("samples")) return f.nb;
  #|         if (name.endsWith("format")) return f.fmt;
  #|         return f.rate;
  #|       }
  #|       case "mbt_wasm_frame_set_width":
  #|       case "mbt_wasm_frame_set_height":
  #|       case "mbt_wasm_frame_set_format":
  #|       case "mbt_wasm_frame_set_nb_samples":
  #|       case "mbt_wasm_frame_set_sample_rate": {
  #|         const f = slot(a[0], "frame");
  #|         if (!f) return -22;
  #|         if (name.endsWith("width")) f.w = a[1];
  #|         else if (name.endsWith("height")) f.h = a[1];
  #|         else if (name.endsWith("format")) f.fmt = a[1];
  #|         else if (name.endsWith("samples")) f.nb = a[1];
  #|         else f.rate = a[1];
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_frame_get_buffer": {
  #|         const f = slot(a[0], "frame");
  #|         if (!f) return -22;
  #|         frameBuf(f);
  #|         return 0;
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
  #|   globalThis.__mbt_ffmpeg_wasm = {
  #|     ready: true,
  #|     allocBytes,
  #|     readBytes,
  #|     free,
  #|     errorMessage: (code) => "Error number " + (code | 0) + " occurred",
  #|     call,
  #|     callString: (name) => name === "mbt_wasm_swresample_configuration" ? "mock-swr" : "",
  #|   };
  #|   globalThis.__mbt_ffmpeg_mock = { heap, slots, stats: () => ({ allocs, frees }) };
  #| }

///|
extern "js" fn js_finish_swr_mock() -> Int32 =
  #| () => {
  #|   const m = globalThis.__mbt_ffmpeg_mock;
  #|   delete globalThis.__mbt_ffmpeg_wasm;
  #|   delete globalThis.__mbt_ffmpeg_mock;
  #|   if (!m) return 0;
  #|   const { allocs, frees } = m.stats();
  #|   return (Math.abs(allocs - frees) + m.heap.size + m.slots.size) | 0;
  #| }

///|
test "SwResample (js): mock bridge handle-table convert with alloc/free balance" {
  js_install_swr_mock()
  let failed : String? = try {
    assert_eq(@SwResample.configuration_string(), "mock-swr")
    assert_true(@SwResample.version_major() > 0U)
    let params = @SwResample.Params::new(
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
    )
    let ctx = @SwResample.open(params)
    assert_true(ctx.is_initialized())
    assert_eq(ctx.get_out_samples(8), 8)
    assert_eq(ctx.get_delay(48000L), 0L)
    let pcm = Bytes::make(16, b'\x00')
    let out_bytes = ctx.convert_bytes(pcm, 8)
    assert_true(out_bytes.length() >= 0)
    let src = @AvUtil.Frame::new()
    src.set_nb_samples(8)
    src.set_format(@SwResample.SAMPLE_FMT_S16)
    src.set_sample_rate(48000)
    src.set_channels(1)
    src.get_buffer(0)
    let dst = @AvUtil.Frame::new()
    ctx.convert_frame(src, dst)
    match ctx.convert(src) {
      Some(f) => f.close()
      None => ()
    }
    ctx.flush(dst)
    @SwResample.prepare_audio_frame(src, @SwResample.CHANNEL_LAYOUT_MONO)
    ctx.close()
    ctx.close()
    src.close()
    dst.close()
    None
  } catch {
    e => Some("\{e}")
  }
  let leaks = js_finish_swr_mock()
  match failed {
    Some(msg) => abort(msg)
    None => ()
  }
  assert_eq(leaks, 0)
}
