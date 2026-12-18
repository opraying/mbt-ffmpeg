// port-status: smoke

///|
test "SwScale (js): get_context reports NotInitialized when Wasm not loaded" {
  assert_eq(@SwScale.AV_PIX_FMT_RGBA, 26)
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
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized error on uninitialized js-wasm")
  }
}
