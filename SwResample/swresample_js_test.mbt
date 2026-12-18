// port-status: smoke

///|
test "SwResample (js): Params + open reports NotInitialized when Wasm not loaded" {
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
