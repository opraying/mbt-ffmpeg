// port-status: smoke

///|
test "SwScale: version components are sane" {
  // libswscale majors span 5 (FFmpeg 4.x) to 10+ (FFmpeg 9.x); guard
  // against link mixups resolving a different prefix's library.
  assert_true(@SwScale.version_major() >= 5U)
  assert_true(@SwScale.version_major() != 0U)
}

///|
test "SwScale: create 64x64 yuv420p->rgb24 context and close idempotently" {
  let ctx = @SwScale.get_context(
    64,
    64,
    @SwScale.AV_PIX_FMT_YUV420P,
    64,
    64,
    @SwScale.AV_PIX_FMT_RGB24,
    @SwScale.SWS_BILINEAR,
  )
  ctx.close()
  // Second close must be a no-op (slot nulled in C), not a double free.
  ctx.close()
}

///|
test "SwScale: non-positive dimensions raise EINVAL" {
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ctx = @SwScale.get_context(
      0,
      64,
      @SwScale.AV_PIX_FMT_YUV420P,
      64,
      64,
      @SwScale.AV_PIX_FMT_RGB24,
      @SwScale.SWS_BILINEAR,
    )
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("zero src_w must raise EINVAL")
  }
}

///|
test "SwScale: scale allocated yuv420p frame into allocated rgb24 frame" {
  // AvUtil exposes no plane write/readback API yet, so the source
  // pixels are whatever av_frame_get_buffer provides; this test pins
  // the success contract (matching geometry/format + allocated
  // planes => sws_scale succeeds) rather than pixel values.
  let ctx = @SwScale.get_context(
    64,
    64,
    @SwScale.AV_PIX_FMT_YUV420P,
    64,
    64,
    @SwScale.AV_PIX_FMT_RGB24,
    @SwScale.SWS_BILINEAR,
  )
  let src = @AvUtil.Frame::new()
  src.set_width(64)
  src.set_height(64)
  src.set_format(@SwScale.AV_PIX_FMT_YUV420P)
  src.get_buffer(0)
  let dst = @AvUtil.Frame::new()
  dst.set_width(64)
  dst.set_height(64)
  dst.set_format(@SwScale.AV_PIX_FMT_RGB24)
  dst.get_buffer(0)
  ctx.scale(src, dst)
  ctx.close()
  src.close()
  dst.close()
}

///|
test "SwScale: scale raises EINVAL for a frame without plane data" {
  let ctx = @SwScale.get_context(
    64,
    64,
    @SwScale.AV_PIX_FMT_YUV420P,
    64,
    64,
    @SwScale.AV_PIX_FMT_RGB24,
    @SwScale.SWS_BILINEAR,
  )
  let src = @AvUtil.Frame::new()
  src.set_width(64)
  src.set_height(64)
  src.set_format(@SwScale.AV_PIX_FMT_YUV420P)
  src.get_buffer(0)
  // dst has matching geometry/format but no allocated buffers.
  let dst = @AvUtil.Frame::new()
  dst.set_width(64)
  dst.set_height(64)
  dst.set_format(@SwScale.AV_PIX_FMT_RGB24)
  let err : @FfmpegRuntime.FFmpegError? = try {
    ctx.scale(src, dst)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("scaling into a buffer-less dst must raise EINVAL")
  }
  ctx.close()
  src.close()
  dst.close()
}

///|
test "SwScale: scale on a closed context raises EINVAL" {
  let ctx = @SwScale.get_context(
    64,
    64,
    @SwScale.AV_PIX_FMT_YUV420P,
    64,
    64,
    @SwScale.AV_PIX_FMT_RGB24,
    @SwScale.SWS_BILINEAR,
  )
  let src = @AvUtil.Frame::new()
  src.set_width(64)
  src.set_height(64)
  src.set_format(@SwScale.AV_PIX_FMT_YUV420P)
  src.get_buffer(0)
  let dst = @AvUtil.Frame::new()
  dst.set_width(64)
  dst.set_height(64)
  dst.set_format(@SwScale.AV_PIX_FMT_RGB24)
  dst.get_buffer(0)
  ctx.close()
  let err : @FfmpegRuntime.FFmpegError? = try {
    ctx.scale(src, dst)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("scaling on a closed context must raise EINVAL")
  }
  src.close()
  dst.close()
}

///|
test "SwScale: AV_PIX_FMT_NONE raises EINVAL without entering libswscale" {
  // sws_getContext with AV_PIX_FMT_NONE asserts/aborts inside some
  // libswscale builds; the overlay must reject it up front instead.
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ctx = @SwScale.get_context(
      64,
      64,
      @SwScale.AV_PIX_FMT_NONE,
      64,
      64,
      @SwScale.AV_PIX_FMT_RGB24,
      @SwScale.SWS_BILINEAR,
    )
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("AV_PIX_FMT_NONE src format must raise EINVAL")
  }
}
