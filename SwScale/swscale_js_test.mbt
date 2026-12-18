// port-status: accepted

///|
fn expect_not_initialized(
  err : @FfmpegRuntime.FFmpegError?,
  what : String,
) -> Unit raise {
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None =>
      abort("\{what}: expected NotInitialized error on uninitialized js-wasm")
  }
}

///|
test "SwScale (js): constants and supported-format table without Wasm" {
  assert_eq(@SwScale.AV_PIX_FMT_RGBA, 26)
  assert_eq(@SwScale.SWS_CS_ITU709, 1)
  assert_eq(@SwScale.SWS_CS_BT709, 1)
  assert_eq(@SwScale.SWS_CS_ITU601, 5)
  assert_eq(@SwScale.SWS_CS_SMPTE240M, 7)
  assert_eq(@SwScale.SWS_CS_BT2020, 9)
  assert_eq(@SwScale.SWS_DIRECT_BGR, 32768)
  assert_eq(@SwScale.SWS_ERROR_DIFFUSION, 8388608)
  assert_true(@SwScale.is_supported_input(@SwScale.AV_PIX_FMT_YUV420P))
  assert_true(@SwScale.is_supported_input(@SwScale.AV_PIX_FMT_RGB24))
  assert_true(@SwScale.is_supported_output(@SwScale.AV_PIX_FMT_RGBA))
  assert_false(@SwScale.is_supported_input(@SwScale.AV_PIX_FMT_NONE))
  assert_false(@SwScale.is_supported_output(@SwScale.AV_PIX_FMT_NONE))
  assert_false(
    @SwScale.is_supported_endianness_conversion(@SwScale.AV_PIX_FMT_RGB24),
  )
  assert_eq(@SwScale.version_major(), 0U)
  assert_false(@SwScale.error_message(-22).is_empty())
}

///|
test "SwScale (js): get_context reports NotInitialized when Wasm not loaded" {
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @SwScale.get_context(
      64,
      64,
      @SwScale.AV_PIX_FMT_YUV420P,
      64,
      64,
      @SwScale.AV_PIX_FMT_RGBA,
      @SwScale.SWS_BILINEAR,
    )
    None
  } catch {
    e => Some(e)
  }
  expect_not_initialized(err, "get_context")
}

///|
test "SwScale (js): SwsContext::new reports NotInitialized when Wasm not loaded" {
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @SwScale.SwsContext::new(
      16,
      16,
      @SwScale.AV_PIX_FMT_RGB24,
      8,
      8,
      @SwScale.AV_PIX_FMT_RGBA,
      @SwScale.SWS_POINT,
    )
    None
  } catch {
    e => Some(e)
  }
  expect_not_initialized(err, "SwsContext::new")
}

///|
test "SwScale (js): invalid geometry still raises EINVAL before Wasm check" {
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @SwScale.get_context(
      0,
      16,
      @SwScale.AV_PIX_FMT_RGB24,
      16,
      16,
      @SwScale.AV_PIX_FMT_RGBA,
      @SwScale.SWS_BILINEAR,
    )
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) =>
      assert_eq(code, @FfmpegRuntime.averror_einval())
    None => abort("zero src_w must raise EINVAL even on js")
  }
}

///|
test "SwScale (js): PIX_FMT_NONE raises EINVAL without requiring Wasm" {
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @SwScale.SwsContext::new(
      8,
      8,
      @SwScale.AV_PIX_FMT_NONE,
      8,
      8,
      @SwScale.AV_PIX_FMT_RGB24,
      @SwScale.SWS_BILINEAR,
    )
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) =>
      assert_eq(code, @FfmpegRuntime.averror_einval())
    None => abort("AV_PIX_FMT_NONE must raise EINVAL on js")
  }
}

///|
extern "js" fn js_install_sws_mock() -> Unit =
  #| () => {
  #|   let nextPtr = 1;
  #|   let nextH = 1;
  #|   let allocs = 0;
  #|   let frees = 0;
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
  #|   const call = (name, ...args) => {
  #|     const a = args.map((x) => x | 0);
  #|     switch (name) {
  #|       case "mbt_wasm_swscale_version":
  #|         return (8 << 16) | (3 << 8) | 100;
  #|       case "mbt_wasm_sws_is_supported_input":
  #|       case "mbt_wasm_sws_is_supported_output":
  #|         return a[0] >= 0 ? 1 : 0;
  #|       case "mbt_wasm_sws_is_supported_endianness_conversion":
  #|         return 0;
  #|       case "mbt_wasm_sws_get_context": {
  #|         const [sw, sh, sf, dw, dh, df, flags] = a;
  #|         if (sw <= 0 || sh <= 0 || dw <= 0 || dh <= 0 || sf < 0 || df < 0) return -22;
  #|         const id = nextH++;
  #|         slots.set(id, { kind: "sws", sw, sh, sf, dw, dh, df, flags });
  #|         return id;
  #|       }
  #|       case "mbt_wasm_sws_free": {
  #|         slots.delete(a[0]);
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_sws_scale": {
  #|         const cs = slot(a[0], "sws");
  #|         const ss = slot(a[1], "frame");
  #|         const ds = slot(a[2], "frame");
  #|         if (!cs || !ss || !ds) return -22;
  #|         return cs.sh;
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
  #|         const n = Math.max(1, f.w) * Math.max(1, f.h) * 8 + Math.max(0, f.nb) * 32 + 64;
  #|         f.planes = [new Uint8Array(n), new Uint8Array(n), new Uint8Array(n), new Uint8Array(n)];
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
  #|     callString: () => "",
  #|   };
  #|   globalThis.__mbt_ffmpeg_mock = { heap, slots, stats: () => ({ allocs, frees }) };
  #| }

///|
extern "js" fn js_finish_sws_mock() -> Int32 =
  #| () => {
  #|   const m = globalThis.__mbt_ffmpeg_mock;
  #|   delete globalThis.__mbt_ffmpeg_wasm;
  #|   delete globalThis.__mbt_ffmpeg_mock;
  #|   if (!m) return 0;
  #|   const { allocs, frees } = m.stats();
  #|   return (Math.abs(allocs - frees) + m.heap.size + m.slots.size) | 0;
  #| }

///|
test "SwScale (js): mock bridge handle-table scale with alloc/free balance" {
  js_install_sws_mock()
  let failed : String? = try {
    assert_true(@SwScale.is_supported_input(@SwScale.AV_PIX_FMT_RGB24))
    assert_true(@SwScale.is_supported_output(@SwScale.AV_PIX_FMT_RGBA))
    assert_false(
      @SwScale.is_supported_endianness_conversion(@SwScale.AV_PIX_FMT_RGB24),
    )
    assert_true(@SwScale.version_major() > 0U)
    let ctx = @SwScale.get_context(
      2,
      2,
      @SwScale.AV_PIX_FMT_RGB24,
      2,
      2,
      @SwScale.AV_PIX_FMT_RGBA,
      @SwScale.SWS_POINT,
    )
    assert_eq(ctx.src_width(), 2)
    assert_eq(ctx.dst_format(), @SwScale.AV_PIX_FMT_RGBA)
    ctx.set_colorspace_details(
      @SwScale.SWS_CS_DEFAULT,
      false,
      @SwScale.SWS_CS_DEFAULT,
      false,
      0,
      @SwScale.SWS_CS_IDENTITY,
      @SwScale.SWS_CS_IDENTITY,
    )
    let src = @AvUtil.Frame::new()
    src.set_width(2)
    src.set_height(2)
    src.set_format(@SwScale.AV_PIX_FMT_RGB24)
    src.get_buffer(0)
    let dst = @AvUtil.Frame::new()
    ctx.scale(src, dst)
    assert_true(dst.has_plane(0))
    ctx.scale_frame(src, dst)
    let packed = ctx.scale_packed(src, Bytes::make(12, b'\x11'), dst)
    assert_true(packed.length() > 0)
    ctx.get_cached_context(
      2,
      2,
      @SwScale.AV_PIX_FMT_RGB24,
      2,
      2,
      @SwScale.AV_PIX_FMT_RGBA,
      @SwScale.SWS_BILINEAR,
    )
    assert_eq(ctx.flags(), @SwScale.SWS_BILINEAR)
    ctx.close()
    ctx.close()
    src.close()
    dst.close()
    None
  } catch {
    e => Some("\{e}")
  }
  let leaks = js_finish_sws_mock()
  match failed {
    Some(msg) => abort(msg)
    None => ()
  }
  assert_eq(leaks, 0)
}
