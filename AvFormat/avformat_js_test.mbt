// port-status: smoke

///|
test "AvFormat (js): open_input reports NotInitialized when Wasm not loaded" {
  assert_eq(@AvFormat.AVMEDIA_TYPE_AUDIO, 1)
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
