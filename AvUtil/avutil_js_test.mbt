// port-status: accepted

///|
test "AvUtil (js): PixelFormat table and AudioFifo planar write/read" {
  match @AvUtil.PixelFormat::from_name("yuv444p") {
    Some(fmt) => {
      assert_eq(fmt.to_int(), @AvUtil.AV_PIX_FMT_YUV444P)
      assert_true(fmt.is_planar())
      assert_eq(fmt.bits_per_pixel(), 24)
    }
    None => abort("yuv444p must resolve on js")
  }
  let fifo = @AvUtil.AudioFifo::new(@AvUtil.AV_SAMPLE_FMT_S16P, 2, 4)
  // planar s16 stereo, 2 samples: L plane then R plane, 4 bytes each
  let data : Bytes = b"\x11\x00\x22\x00\x33\x00\x44\x00"
  fifo.write_bytes(data, 2)
  assert_eq(fifo.size(), 2)
  assert_eq(fifo.peek_bytes(2), data)
  let out = fifo.read_bytes(2)
  assert_eq(out, data)
  fifo.close()
}

///|
test "AvUtil (js): queries fall back without Wasm" {
  assert_eq(@AvUtil.version(), 0U)
  assert_eq(@AvUtil.version_major(), 0U)
  assert_eq(@AvUtil.configuration_string(), "js-wasm (uninitialized)")
  assert_eq(@AvUtil.license_string(), "js-wasm (uninitialized)")
  assert_false(@AvUtil.error_message(-22).is_empty())
  match @AvUtil.SampleFormat::from_name("fltp") {
    Some(fmt) => {
      assert_eq(fmt.to_int(), @AvUtil.AV_SAMPLE_FMT_FLTP)
      assert_eq(fmt.bytes_per_sample(), 4)
      assert_eq(fmt.name(), "fltp")
    }
    None => abort("fltp fallback")
  }
}

///|
extern "js" fn js_install_avutil_mock() -> Unit =
  #| () => {
  #|   const prev = globalThis.__mbt_ffmpeg_wasm;
  #|   let nextPtr = 1;
  #|   let allocs = 0;
  #|   let frees = 0;
  #|   const heap = new Map();
  #|   const u8of = (bytes) => bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes || []);
  #|   const readStr = (ptr, len) => {
  #|     const buf = heap.get(ptr | 0);
  #|     if (!buf || (len | 0) <= 0) return "";
  #|     return new TextDecoder().decode(buf.subarray(0, len | 0));
  #|   };
  #|   const pix = {
  #|     none: -1, yuv420p: 0, yuyv422: 1, rgb24: 2, bgr24: 3, yuv422p: 4,
  #|     yuv444p: 5, gray: 8, gray8: 8, nv12: 23, nv21: 24, argb: 25, rgba: 26,
  #|     abgr: 27, bgra: 28,
  #|   };
  #|   const pixName = {
  #|     [-1]: "none", 0: "yuv420p", 1: "yuyv422", 2: "rgb24", 3: "bgr24",
  #|     4: "yuv422p", 5: "yuv444p", 8: "gray", 23: "nv12", 24: "nv21",
  #|     25: "argb", 26: "rgba", 27: "abgr", 28: "bgra",
  #|   };
  #|   const samp = {
  #|     none: -1, u8: 0, s16: 1, s32: 2, flt: 3, dbl: 4, u8p: 5, s16p: 6,
  #|     s32p: 7, fltp: 8, dblp: 9, s64: 10, s64p: 11,
  #|   };
  #|   const sampName = {
  #|     [-1]: "none", 0: "u8", 1: "s16", 2: "s32", 3: "flt", 4: "dbl",
  #|     5: "u8p", 6: "s16p", 7: "s32p", 8: "fltp", 9: "dblp", 10: "s64", 11: "s64p",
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
  #|       case "mbt_wasm_avutil_version":
  #|         return (58 << 16) | (29 << 8) | 100;
  #|       case "mbt_wasm_pix_fmt_from_name": {
  #|         const s = readStr(a[0], a[1]);
  #|         return Object.prototype.hasOwnProperty.call(pix, s) ? pix[s] : -1;
  #|       }
  #|       case "mbt_wasm_pix_fmt_nb_planes":
  #|         return a[0] === 0 ? 3 : a[0] >= 0 ? 1 : 0;
  #|       case "mbt_wasm_sample_fmt_from_name": {
  #|         const s = readStr(a[0], a[1]);
  #|         return Object.prototype.hasOwnProperty.call(samp, s) ? samp[s] : -1;
  #|       }
  #|       case "mbt_wasm_bytes_per_sample": {
  #|         const c = a[0] | 0;
  #|         if (c === 0 || c === 5) return 1;
  #|         if (c === 1 || c === 6) return 2;
  #|         if (c === 2 || c === 3 || c === 7 || c === 8) return 4;
  #|         if (c === 4 || c === 9 || c === 10 || c === 11) return 8;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_hwdevice_find_type_by_name": {
  #|         const s = readStr(a[0], a[1]);
  #|         if (s === "cuda") return 2;
  #|         if (s === "vaapi") return 3;
  #|         if (s === "videotoolbox") return 7;
  #|         if (s === "d3d11va") return 8;
  #|         if (s === "mediacodec") return 11;
  #|         if (s === "vulkan") return 12;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_hwdevice_iterate_types":
  #|         return (a[0] | 0) === 0 ? 2 : 0;
  #|       case "mbt_wasm_hwdevice_create":
  #|         return (a[0] | 0) <= 0 ? -22 : -5;
  #|       case "mbt_wasm_hwdevice_close":
  #|         return 0;
  #|       default:
  #|         throw new Error("mbt_ffmpeg_wasm export not found: _" + name);
  #|     }
  #|   };
  #|   const callString = (name, ...args) => {
  #|     const a0 = args[0] | 0;
  #|     if (name === "mbt_wasm_avutil_configuration") return "--enable-avutil (mock)";
  #|     if (name === "mbt_wasm_avutil_license") return "LGPL version 2.1 or later";
  #|     if (name === "mbt_wasm_strerror") {
  #|       if (a0 === -22) return "Invalid argument";
  #|       return "Error number " + a0 + " occurred";
  #|     }
  #|     if (name === "mbt_wasm_pix_fmt_name") return pixName[a0] || "";
  #|     if (name === "mbt_wasm_sample_fmt_name") return sampName[a0] || "";
  #|     if (name === "mbt_wasm_hwdevice_get_type_name") {
  #|       if (a0 === 2) return "cuda";
  #|       if (a0 === 3) return "vaapi";
  #|       if (a0 === 7) return "videotoolbox";
  #|       if (a0 === 8) return "d3d11va";
  #|       if (a0 === 11) return "mediacodec";
  #|       if (a0 === 12) return "vulkan";
  #|       return "";
  #|     }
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
  #|   globalThis.__mbt_ffmpeg_mock = { heap, stats: () => ({ allocs, frees }) };
  #| }

///|
extern "js" fn js_finish_avutil_mock() -> Int32 =
  #| () => {
  #|   const m = globalThis.__mbt_ffmpeg_mock;
  #|   const prev = globalThis.__mbt_ffmpeg_wasm_prev;
  #|   delete globalThis.__mbt_ffmpeg_wasm;
  #|   delete globalThis.__mbt_ffmpeg_mock;
  #|   delete globalThis.__mbt_ffmpeg_wasm_prev;
  #|   if (prev) globalThis.__mbt_ffmpeg_wasm = prev;
  #|   if (!m) return 0;
  #|   const { allocs, frees } = m.stats();
  #|   return (Math.abs(allocs - frees) + m.heap.size) | 0;
  #| }

///|
test "AvUtil (js): mock bridge queries with alloc/free balance" {
  js_install_avutil_mock()
  let failed : String? = try {
    assert_eq(@AvUtil.version_major(), 58U)
    assert_eq(@AvUtil.version_minor(), 29U)
    assert_eq(@AvUtil.version_micro(), 100U)
    assert_eq(@AvUtil.configuration_string(), "--enable-avutil (mock)")
    assert_eq(@AvUtil.license_string(), "LGPL version 2.1 or later")
    assert_eq(@AvUtil.error_message(-22), "Invalid argument")
    match @AvUtil.PixelFormat::from_name("yuv444p") {
      Some(fmt) => {
        assert_eq(fmt.to_int(), @AvUtil.AV_PIX_FMT_YUV444P)
        assert_eq(fmt.name(), "yuv444p")
      }
      None => abort("mock yuv444p")
    }
    match @AvUtil.PixelFormat::from_name("not_a_pix_fmt") {
      None => ()
      Some(_) => abort("unknown pix fmt must be None")
    }
    match @AvUtil.SampleFormat::from_name("s16p") {
      Some(fmt) => {
        assert_eq(fmt.to_int(), @AvUtil.AV_SAMPLE_FMT_S16P)
        assert_eq(fmt.name(), "s16p")
        assert_eq(fmt.bytes_per_sample(), 2)
      }
      None => abort("mock s16p")
    }
    match @AvUtil.SampleFormat::from_name("nope") {
      None => ()
      Some(_) => abort("unknown sample fmt must be None")
    }
    // Pure-JS Frame / Dictionary / AudioFifo still work with the bridge live.
    let frame = @AvUtil.Frame::new()
    frame.set_width(2)
    frame.set_height(2)
    frame.set_format(@AvUtil.AV_PIX_FMT_RGB24)
    frame.get_buffer(0)
    assert_true(frame.has_plane(0))
    frame.close()
    let dict = @AvUtil.Dictionary::new()
    dict.set("k", "v")
    assert_eq(dict.get("k"), Some("v"))
    dict.close()
    let fifo = @AvUtil.AudioFifo::new(@AvUtil.AV_SAMPLE_FMT_S16, 1, 4)
    fifo.write_bytes(b"\x01\x00\x02\x00", 2)
    assert_eq(fifo.size(), 2)
    fifo.close()
    None
  } catch {
    e => Some("\{e}")
  }
  let leaks = js_finish_avutil_mock()
  match failed {
    Some(msg) => abort(msg)
    None => ()
  }
  assert_eq(leaks, 0)
}

///|
test "AvUtil (js): HwDeviceContext without Wasm is empty / NotInitialized" {
  ignore(js_finish_avutil_mock())
  assert_eq(@AvUtil.list_hw_device_types().length(), 0)
  assert_eq(
    @AvUtil.hwdevice_find_type_by_name("cuda"),
    @AvUtil.HWDEVICE_TYPE_NONE,
  )
  assert_eq(@AvUtil.hwdevice_get_type_name(2), "")
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvUtil.HwDeviceContext::create(2)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("create without Wasm must raise NotInitialized")
  }
}

///|
test "AvUtil (js): HwDeviceContext mock iterate and name round-trip" {
  js_install_avutil_mock()
  let types = @AvUtil.list_hw_device_types()
  assert_true(types.length() >= 1)
  assert_eq(@AvUtil.hwdevice_find_type_by_name("cuda"), 2)
  assert_eq(@AvUtil.hwdevice_get_type_name(2), "cuda")
  let none_err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvUtil.HwDeviceContext::create(0)
    None
  } catch {
    e => Some(e)
  }
  match none_err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("create(0) must raise EINVAL")
  }
  let miss : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvUtil.HwDeviceContext::create(2)
    None
  } catch {
    e => Some(e)
  }
  match miss {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_true(code < 0)
    None => abort("mock cuda create must fail (no device)")
  }
  let leaks = js_finish_avutil_mock()
  assert_eq(leaks, 0)
}

///|
extern "js" fn js_install_resident_frame_mock() -> Int32 =
  #| () => {
  #|   const mem = new Uint8Array(65536);
  #|   let bump = 64;
  #|   const slots = new Map();
  #|   let nextH = 1;
  #|   let copyToCalls = 0;
  #|   let copyFromCalls = 0;
  #|   const alloc = (n) => { const p = bump; bump += (n | 0) + 16; return p; };
  #|   const plane0 = new Uint8Array(16).fill(0x77);
  #|   const plane1 = new Uint8Array(4).fill(0x33);
  #|   const plane2 = new Uint8Array(4).fill(0x99);
  #|   const id = nextH++;
  #|   slots.set(id, { w: 4, h: 4, fmt: 0, planes: [plane0, plane1, plane2], linesizes: [4, 2, 2] });
  #|   const call = (name, ...a) => {
  #|     switch (name) {
  #|       case "mbt_wasm_frame_close": slots.delete(a[0] | 0); return 0;
  #|       case "mbt_wasm_frame_width": return (slots.get(a[0] | 0) || { w: 0 }).w;
  #|       case "mbt_wasm_frame_height": return (slots.get(a[0] | 0) || { h: 0 }).h;
  #|       case "mbt_wasm_frame_format": return (slots.get(a[0] | 0) || { fmt: -1 }).fmt;
  #|       case "mbt_wasm_frame_nb_samples": return 0;
  #|       case "mbt_wasm_frame_sample_rate": return 0;
  #|       case "mbt_wasm_frame_channels": return 0;
  #|       case "mbt_wasm_frame_has_plane": {
  #|         const f = slots.get(a[0] | 0); return f && f.planes[a[1] | 0] ? 1 : 0;
  #|       }
  #|       case "mbt_wasm_frame_plane_linesize": {
  #|         const f = slots.get(a[0] | 0); return f ? (f.linesizes[a[1] | 0] || 0) : 0;
  #|       }
  #|       case "mbt_wasm_frame_plane_size": {
  #|         const f = slots.get(a[0] | 0); return f && f.planes[a[1] | 0] ? f.planes[a[1] | 0].length : 0;
  #|       }
  #|       case "mbt_wasm_frame_copy_plane_to": {
  #|         copyToCalls++;
  #|         const f = slots.get(a[0] | 0);
  #|         const pl = f && f.planes[a[1] | 0];
  #|         if (!pl) return -22;
  #|         const n = Math.min(a[3] | 0, pl.length);
  #|         mem.set(pl.subarray(0, n), a[2] | 0);
  #|         return n;
  #|       }
  #|       case "mbt_wasm_frame_copy_plane_from": {
  #|         copyFromCalls++;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_handles_live": return slots.size;
  #|       default: return 0;
  #|     }
  #|   };
  #|   globalThis.__mbt_ffmpeg_wasm = {
  #|     ready: true,
  #|     scratchAlloc: (n) => alloc(n),
  #|     readBytesInto: (ptr, len, dst) => dst.set(mem.subarray(ptr, ptr + len), 0),
  #|     readBytes: (ptr, len) => mem.slice(ptr, ptr + len),
  #|     call,
  #|     call0: (n) => call(n),
  #|     call1: (n, a0) => call(n, a0),
  #|     call2: (n, a0, a1) => call(n, a0, a1),
  #|     call4: (n, a0, a1, a2, a3) => call(n, a0, a1, a2, a3),
  #|     handlesLive: () => slots.size,
  #|     errorMessage: (c) => "err " + c,
  #|   };
  #|   globalThis.__mbt_res_stats = () => ({ copyToCalls, copyFromCalls, live: slots.size });
  #|   return id;
  #| }

///|
extern "js" fn js_resident_copy_to_calls() -> Int32 =
  #| () => (globalThis.__mbt_res_stats ? globalThis.__mbt_res_stats().copyToCalls : -1)

///|
extern "js" fn js_resident_copy_from_calls() -> Int32 =
  #| () => (globalThis.__mbt_res_stats ? globalThis.__mbt_res_stats().copyFromCalls : -1)

///|
extern "js" fn js_clear_resident_mock() -> Unit =
  #| () => { delete globalThis.__mbt_ffmpeg_wasm; delete globalThis.__mbt_res_stats; }

///|
test "AvUtil (js): Wasm-resident Frame lazy sync, direct read_plane_into, zero leaks" {
  let h = js_install_resident_frame_mock()
  let frame = @AvUtil.wasm_adopt_frame(h)
  // Adopting must NOT download any plane bytes.
  assert_eq(js_resident_copy_to_calls(), 0)
  assert_eq(@FfmpegRuntime.wasm_handles_live(), 1)
  assert_eq(frame.width(), 4)
  assert_eq(frame.height(), 4)
  assert_true(frame.has_plane(0))
  assert_eq(frame.plane_size(0), 16)
  assert_eq(frame.plane_size(1), 4)
  assert_eq(js_resident_copy_to_calls(), 0)

  // Borrowing a clean resident handle returns the same slot with zero uploads.
  let (bh, is_temp) = @AvUtil.wasm_borrow_frame(frame)
  assert_eq(bh, h)
  assert_false(is_temp)
  assert_eq(js_resident_copy_from_calls(), 0)

  // read_plane_into reads plane 0 directly from Wasm without materializing planes 1/2.
  let dst : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  assert_eq(frame.read_plane_into(0, dst), 16)
  assert_eq(dst[0], b'\x77')
  assert_eq(dst[15], b'\x77')
  assert_eq(js_resident_copy_to_calls(), 1)

  // Closing releases the resident handle cleanly.
  frame.close()
  assert_eq(@FfmpegRuntime.wasm_handles_live(), 0)

  // Stale handle detection across bridge generation change.
  let h2 = js_install_resident_frame_mock()
  let f2 = @AvUtil.wasm_adopt_frame(h2)
  assert_eq(@FfmpegRuntime.wasm_handles_live(), 1)
  // Replace bridge (new generation) -> f2.close() must NOT close handle in new bridge.
  let _ = js_install_resident_frame_mock()
  assert_eq(@FfmpegRuntime.wasm_handles_live(), 1)
  f2.close()
  assert_eq(@FfmpegRuntime.wasm_handles_live(), 1)
  js_clear_resident_mock()
}
