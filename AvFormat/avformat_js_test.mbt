// port-status: accepted

///|
extern "js" fn js_install_avformat_probe_mock() -> Unit =
  #| () => {
  #|   globalThis.__mbt_ffmpeg_wasm = {
  #|     ready: true,
  #|     allocBytes: (bytes) => {
  #|       const u8 = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  #|       return u8.length === 0 ? 0 : 1;
  #|     },
  #|     readBytes: () => new Uint8Array(0),
  #|     free: () => {},
  #|     errorMessage: (code) => "mock error " + code,
  #|     call: (name, ...args) => {
  #|       if (name === "mbt_wasm_avformat_version") return (60 << 16) | (16 << 8) | 100;
  #|       if (name === "mbt_wasm_probe_buffer") {
  #|         const len = (args[1] | 0);
  #|         return len > 0 ? 1 : -22;
  #|       }
  #|       return -1347179086;
  #|     },
  #|     callString: () => "",
  #|   };
  #| }

///|
extern "js" fn js_reset_ffmpeg_wasm() -> Unit =
  #| () => { delete globalThis.__mbt_ffmpeg_wasm; }

///|
test "AvFormat (js): media type and seek flag constants" {
  assert_eq(@AvFormat.AVMEDIA_TYPE_AUDIO, 1)
  assert_eq(@AvFormat.AVMEDIA_TYPE_VIDEO, 0)
  assert_eq(@AvFormat.AVSEEK_FLAG_BACKWARD, 1)
  assert_eq(@AvFormat.AVSEEK_FLAG_BYTE, 2)
  assert_eq(@AvFormat.AVSEEK_FLAG_ANY, 4)
  assert_eq(@AvFormat.AVSEEK_FLAG_FRAME, 8)
  assert_eq(@AvFormat.version_major(), 0U)
}

///|
test "AvFormat (js): open_input reports NotInitialized when Wasm not loaded" {
  js_reset_ffmpeg_wasm()
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_input(@utf8.encode("tone.wav"))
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
test "AvFormat (js): open_input_bytes reports NotInitialized when Wasm not loaded" {
  js_reset_ffmpeg_wasm()
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_input_bytes(b"\x00\x01\x02\x03")
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized from open_input_bytes")
  }
}

///|
test "AvFormat (js): mux APIs report NotInitialized when Wasm not loaded" {
  js_reset_ffmpeg_wasm()
  let err_path : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_output_path(@utf8.encode("out.wav"))
    None
  } catch {
    e => Some(e)
  }
  match err_path {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized from open_output_path")
  }
  let err_bytes : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_output_bytes("wav")
    None
  } catch {
    e => Some(e)
  }
  match err_bytes {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized from open_output_bytes")
  }
}

///|
test "AvFormat (js): mock probe_buffer drives open_input_bytes" {
  js_reset_ffmpeg_wasm()
  js_install_avformat_probe_mock()
  assert_eq(@AvFormat.version_major(), 60U)
  let ctx = @AvFormat.open_input_bytes(b"\x52\x49\x46\x46")
  assert_eq(ctx.stream_count(), 1)
  assert_eq(ctx.format_name(), None)
  assert_eq(ctx.find_best_stream(@AvFormat.AVMEDIA_TYPE_AUDIO), None)
  let meta = ctx.stream_metadata(0)
  assert_eq(meta.count(), 0)
  meta.close()
  let seek_err : @FfmpegRuntime.FFmpegError? = try {
    ctx.seek_frame(0, 0L, 0)
    None
  } catch {
    e => Some(e)
  }
  match seek_err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("seek_frame has no wasm handle export")
  }
  ctx.close()
  assert_eq(ctx.stream_count(), 0)
  let empty_err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_input_bytes(Bytes::make(0, b'\x00'))
    None
  } catch {
    e => Some(e)
  }
  match empty_err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) =>
      assert_eq(code, @FfmpegRuntime.averror_einval())
    None => abort("empty buffer must raise EINVAL even with a mock bridge")
  }
  js_reset_ffmpeg_wasm()
}
