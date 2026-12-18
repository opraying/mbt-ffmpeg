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
