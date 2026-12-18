// port-status: accepted

///|
fn expect_einval(
  err : @FfmpegRuntime.FFmpegError?,
  what : String,
) -> Unit raise {
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) =>
      assert_eq(code, @FfmpegRuntime.averror_einval())
    None => abort("\{what} must raise EINVAL")
  }
}

///|
fn solid_rgb24(
  frame : @AvUtil.Frame,
  r : Byte,
  g : Byte,
  b : Byte,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let w = frame.width().to_int()
  let h = frame.height().to_int()
  let stride = frame.plane_linesize(0).to_int()
  let buf = Bytes::makei(stride * h, fn(i) {
    let x = i % stride
    if x < w * 3 {
      let k = x % 3
      if k == 0 {
        r
      } else if k == 1 {
        g
      } else {
        b
      }
    } else {
      b'\x00'
    }
  })
  frame.copy_plane_from(0, buf)
}

///|
fn packed_rgb24_solid(
  w : Int32,
  h : Int32,
  r : Byte,
  g : Byte,
  b : Byte,
) -> Bytes {
  Bytes::makei(w * 3 * h, fn(i) {
    let k = i % 3
    if k == 0 {
      r
    } else if k == 1 {
      g
    } else {
      b
    }
  })
}

///|
fn near_byte(a : Byte, b : Byte, tol : Int32) -> Bool {
  let x = a.to_int()
  let y = b.to_int()
  let d = if x > y { x - y } else { y - x }
  d <= tol
}

///|
fn rgb24_at(
  data : Bytes,
  stride : Int32,
  x : Int32,
  y : Int32,
) -> (Byte, Byte, Byte) {
  let i = y * stride + x * 3
  (data[i], data[i + 1], data[i + 2])
}

///|
fn rgba_at(
  data : Bytes,
  stride : Int32,
  x : Int32,
  y : Int32,
) -> (Byte, Byte, Byte, Byte) {
  let i = y * stride + x * 4
  (data[i], data[i + 1], data[i + 2], data[i + 3])
}

///|
fn alloc_video(
  width : Int32,
  height : Int32,
  format : Int32,
) -> @AvUtil.Frame raise @FfmpegRuntime.FFmpegError {
  let frame = @AvUtil.Frame::new()
  frame.set_width(width)
  frame.set_height(height)
  frame.set_format(format)
  frame.get_buffer(0)
  frame
}

///|
test "SwScale: version components are sane" {
  // libswscale majors span 5 (FFmpeg 4.x) to 10+ (FFmpeg 9.x); guard
  // against link mixups resolving a different prefix's library.
  assert_true(@SwScale.version_major() >= 5U)
  assert_true(@SwScale.version_major() != 0U)
  assert_false(@SwScale.error_message(-22).is_empty())
}

///|
test "SwScale: supported input/output/endianness queries" {
  assert_true(@SwScale.is_supported_input(@SwScale.AV_PIX_FMT_YUV420P))
  assert_true(@SwScale.is_supported_input(@SwScale.AV_PIX_FMT_RGB24))
  assert_true(@SwScale.is_supported_output(@SwScale.AV_PIX_FMT_RGB24))
  assert_true(@SwScale.is_supported_output(@SwScale.AV_PIX_FMT_RGBA))
  assert_false(@SwScale.is_supported_input(@SwScale.AV_PIX_FMT_NONE))
  assert_false(@SwScale.is_supported_output(@SwScale.AV_PIX_FMT_NONE))
  assert_false(
    @SwScale.is_supported_endianness_conversion(@SwScale.AV_PIX_FMT_NONE),
  )
}

///|
test "SwScale: create 64x64 yuv420p->rgb24 context and close idempotently" {
  let ctx = @SwScale.SwsContext::new(
    64,
    64,
    @SwScale.AV_PIX_FMT_YUV420P,
    64,
    64,
    @SwScale.AV_PIX_FMT_RGB24,
    @SwScale.SWS_BILINEAR,
  )
  assert_eq(ctx.src_width(), 64)
  assert_eq(ctx.src_height(), 64)
  assert_eq(ctx.src_format(), @SwScale.AV_PIX_FMT_YUV420P)
  assert_eq(ctx.dst_width(), 64)
  assert_eq(ctx.dst_height(), 64)
  assert_eq(ctx.dst_format(), @SwScale.AV_PIX_FMT_RGB24)
  assert_eq(ctx.flags(), @SwScale.SWS_BILINEAR)
  ctx.close()
  // Second close must be a no-op (slot nulled in C), not a double free.
  ctx.close()
  assert_eq(ctx.src_width(), 0)
  assert_eq(ctx.dst_format(), @SwScale.AV_PIX_FMT_NONE)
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
  expect_einval(err, "zero src_w")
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
  expect_einval(err, "AV_PIX_FMT_NONE src format")
}

///|
test "SwScale: scale allocated yuv420p frame into allocated rgb24 frame" {
  let ctx = @SwScale.get_context(
    64,
    64,
    @SwScale.AV_PIX_FMT_YUV420P,
    64,
    64,
    @SwScale.AV_PIX_FMT_RGB24,
    @SwScale.SWS_BILINEAR,
  )
  let src = alloc_video(64, 64, @SwScale.AV_PIX_FMT_YUV420P)
  let dst = alloc_video(64, 64, @SwScale.AV_PIX_FMT_RGB24)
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
  let src = alloc_video(64, 64, @SwScale.AV_PIX_FMT_YUV420P)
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
  expect_einval(err, "scaling into a buffer-less dst")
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
  let src = alloc_video(64, 64, @SwScale.AV_PIX_FMT_YUV420P)
  let dst = alloc_video(64, 64, @SwScale.AV_PIX_FMT_RGB24)
  ctx.close()
  let err : @FfmpegRuntime.FFmpegError? = try {
    ctx.scale(src, dst)
    None
  } catch {
    e => Some(e)
  }
  expect_einval(err, "scaling on a closed context")
  src.close()
  dst.close()
}

///|
test "SwScale: RGB24 -> RGBA is pixel-accurate (opaque alpha)" {
  let w : Int32 = 8
  let h : Int32 = 8
  let flags = @SwScale.SWS_POINT |
    @SwScale.SWS_ACCURATE_RND |
    @SwScale.SWS_BITEXACT
  let ctx = @SwScale.SwsContext::new(
    w,
    h,
    @SwScale.AV_PIX_FMT_RGB24,
    w,
    h,
    @SwScale.AV_PIX_FMT_RGBA,
    flags,
  )
  let src = alloc_video(w, h, @SwScale.AV_PIX_FMT_RGB24)
  solid_rgb24(src, b'\xC8', b'\x40', b'\x20')
  let dst = alloc_video(w, h, @SwScale.AV_PIX_FMT_RGBA)
  ctx.scale_frame(src, dst)
  let stride = dst.plane_linesize(0).to_int()
  match dst.plane_bytes(0, dst.plane_linesize(0) * h) {
    None => abort("RGBA plane missing")
    Some(data) => {
      let (r0, g0, b0, a0) = rgba_at(data, stride, 0, 0)
      assert_eq(r0, b'\xC8')
      assert_eq(g0, b'\x40')
      assert_eq(b0, b'\x20')
      assert_eq(a0, b'\xFF')
      let (r1, g1, b1, a1) = rgba_at(data, stride, 7, 7)
      assert_eq(r1, b'\xC8')
      assert_eq(g1, b'\x40')
      assert_eq(b1, b'\x20')
      assert_eq(a1, b'\xFF')
    }
  }
  ctx.close()
  src.close()
  dst.close()
}

///|
test "SwScale: RGB24 -> YUV420P -> RGB24 round-trip within tolerance" {
  let w : Int32 = 16
  let h : Int32 = 16
  let flags = @SwScale.SWS_POINT | @SwScale.SWS_ACCURATE_RND
  let to_yuv = @SwScale.SwsContext::new(
    w,
    h,
    @SwScale.AV_PIX_FMT_RGB24,
    w,
    h,
    @SwScale.AV_PIX_FMT_YUV420P,
    flags,
  )
  to_yuv.set_colorspace(
    @SwScale.SWS_CS_ITU601,
    false,
    @SwScale.SWS_CS_BT601,
    false,
  )
  let src = alloc_video(w, h, @SwScale.AV_PIX_FMT_RGB24)
  solid_rgb24(src, b'\xFF', b'\x00', b'\x00')
  let yuv = alloc_video(w, h, @SwScale.AV_PIX_FMT_YUV420P)
  to_yuv.scale_frame(src, yuv)
  assert_true(yuv.has_plane(0))
  assert_true(yuv.has_plane(1))
  assert_true(yuv.has_plane(2))
  // Limited-range BT.601 red: Y≈81, U≈90, V≈240.
  match yuv.plane_bytes(0, 1) {
    Some(y0) => assert_true(near_byte(y0[0], b'\x51', 8))
    None => abort("Y plane missing")
  }
  match yuv.plane_bytes(1, 1) {
    Some(u0) => assert_true(near_byte(u0[0], b'\x5A', 10))
    None => abort("U plane missing")
  }
  match yuv.plane_bytes(2, 1) {
    Some(v0) => assert_true(near_byte(v0[0], b'\xF0', 10))
    None => abort("V plane missing")
  }

  let back = @SwScale.SwsContext::new(
    w,
    h,
    @SwScale.AV_PIX_FMT_YUV420P,
    w,
    h,
    @SwScale.AV_PIX_FMT_RGB24,
    flags,
  )
  back.set_colorspace_details(
    @SwScale.SWS_CS_ITU601,
    false,
    @SwScale.SWS_CS_ITU601,
    false,
    0,
    @SwScale.SWS_CS_IDENTITY,
    @SwScale.SWS_CS_IDENTITY,
  )
  let rgb = alloc_video(w, h, @SwScale.AV_PIX_FMT_RGB24)
  back.scale_frame(yuv, rgb)
  let stride = rgb.plane_linesize(0).to_int()
  match rgb.plane_bytes(0, rgb.plane_linesize(0) * h) {
    None => abort("round-trip RGB plane missing")
    Some(data) => {
      let (r, g, b) = rgb24_at(data, stride, 8, 8)
      assert_true(near_byte(r, b'\xFF', 12))
      assert_true(near_byte(g, b'\x00', 12))
      assert_true(near_byte(b, b'\x00', 12))
    }
  }
  to_yuv.close()
  back.close()
  src.close()
  yuv.close()
  rgb.close()
}

///|
test "SwScale: downscale and upscale report destination dimensions" {
  let src = alloc_video(32, 32, @SwScale.AV_PIX_FMT_RGB24)
  solid_rgb24(src, b'\x10', b'\x20', b'\x30')
  let down = @SwScale.SwsContext::new(
    32,
    32,
    @SwScale.AV_PIX_FMT_RGB24,
    16,
    8,
    @SwScale.AV_PIX_FMT_RGB24,
    @SwScale.SWS_AREA,
  )
  let small = @AvUtil.Frame::new()
  down.scale_frame(src, small)
  assert_eq(small.width(), 16)
  assert_eq(small.height(), 8)
  assert_eq(small.format(), @SwScale.AV_PIX_FMT_RGB24)
  assert_true(small.has_plane(0))
  let up = @SwScale.SwsContext::new(
    16,
    8,
    @SwScale.AV_PIX_FMT_RGB24,
    48,
    24,
    @SwScale.AV_PIX_FMT_RGB24,
    @SwScale.SWS_BILINEAR,
  )
  let big = @AvUtil.Frame::new()
  up.scale_frame(small, big)
  assert_eq(big.width(), 48)
  assert_eq(big.height(), 24)
  assert_true(big.has_plane(0))
  down.close()
  up.close()
  src.close()
  small.close()
  big.close()
}

///|
test "SwScale: get_cached_context reconfigures geometry in place" {
  let ctx = @SwScale.SwsContext::new(
    32,
    32,
    @SwScale.AV_PIX_FMT_RGB24,
    32,
    32,
    @SwScale.AV_PIX_FMT_RGB24,
    @SwScale.SWS_POINT,
  )
  let src32 = alloc_video(32, 32, @SwScale.AV_PIX_FMT_RGB24)
  solid_rgb24(src32, b'\xAA', b'\xBB', b'\xCC')
  let dst32 = alloc_video(32, 32, @SwScale.AV_PIX_FMT_RGB24)
  ctx.scale(src32, dst32)

  ctx.get_cached_context(
    16,
    16,
    @SwScale.AV_PIX_FMT_RGB24,
    8,
    8,
    @SwScale.AV_PIX_FMT_RGBA,
    @SwScale.SWS_POINT,
  )
  assert_eq(ctx.src_width(), 16)
  assert_eq(ctx.src_height(), 16)
  assert_eq(ctx.dst_width(), 8)
  assert_eq(ctx.dst_height(), 8)
  assert_eq(ctx.dst_format(), @SwScale.AV_PIX_FMT_RGBA)

  let src16 = alloc_video(16, 16, @SwScale.AV_PIX_FMT_RGB24)
  solid_rgb24(src16, b'\x11', b'\x22', b'\x33')
  let dst8 = @AvUtil.Frame::new()
  ctx.scale_frame(src16, dst8)
  assert_eq(dst8.width(), 8)
  assert_eq(dst8.height(), 8)
  assert_eq(dst8.format(), @SwScale.AV_PIX_FMT_RGBA)

  let err : @FfmpegRuntime.FFmpegError? = try {
    ctx.scale(src32, dst32)
    None
  } catch {
    e => Some(e)
  }
  expect_einval(err, "scale with stale geometry after cache reconfig")

  ctx.close()
  src32.close()
  dst32.close()
  src16.close()
  dst8.close()
}

///|
test "SwScale: get_cached_context rejects NONE and closed handles" {
  let ctx = @SwScale.SwsContext::new(
    8,
    8,
    @SwScale.AV_PIX_FMT_RGB24,
    8,
    8,
    @SwScale.AV_PIX_FMT_RGB24,
    @SwScale.SWS_POINT,
  )
  let bad : @FfmpegRuntime.FFmpegError? = try {
    ctx.get_cached_context(
      8,
      8,
      @SwScale.AV_PIX_FMT_NONE,
      8,
      8,
      @SwScale.AV_PIX_FMT_RGB24,
      @SwScale.SWS_POINT,
    )
    None
  } catch {
    e => Some(e)
  }
  expect_einval(bad, "cached context with PIX_FMT_NONE")
  ctx.close()
  let closed : @FfmpegRuntime.FFmpegError? = try {
    ctx.get_cached_context(
      8,
      8,
      @SwScale.AV_PIX_FMT_RGB24,
      8,
      8,
      @SwScale.AV_PIX_FMT_RGB24,
      @SwScale.SWS_POINT,
    )
    None
  } catch {
    e => Some(e)
  }
  expect_einval(closed, "cached context on closed handle")
}

///|
test "SwScale: scale_slice full height matches scale" {
  let w : Int32 = 8
  let h : Int32 = 8
  let ctx = @SwScale.SwsContext::new(
    w,
    h,
    @SwScale.AV_PIX_FMT_RGB24,
    w,
    h,
    @SwScale.AV_PIX_FMT_RGB24,
    @SwScale.SWS_POINT,
  )
  let src = alloc_video(w, h, @SwScale.AV_PIX_FMT_RGB24)
  solid_rgb24(src, b'\x01', b'\x02', b'\x03')
  let dst = alloc_video(w, h, @SwScale.AV_PIX_FMT_RGB24)
  ctx.scale_slice(src, 0, h, dst)
  let stride = dst.plane_linesize(0).to_int()
  match dst.plane_bytes(0, dst.plane_linesize(0) * h) {
    None => abort("slice dst plane missing")
    Some(data) => {
      let (r, g, b) = rgb24_at(data, stride, 0, 0)
      assert_eq(r, b'\x01')
      assert_eq(g, b'\x02')
      assert_eq(b, b'\x03')
    }
  }
  ctx.close()
  src.close()
  dst.close()
}

///|
test "SwScale: scale_packed RGB24 -> RGBA via Frame Bytes helpers" {
  let w : Int32 = 4
  let h : Int32 = 4
  let ctx = @SwScale.SwsContext::new(
    w,
    h,
    @SwScale.AV_PIX_FMT_RGB24,
    w,
    h,
    @SwScale.AV_PIX_FMT_RGBA,
    @SwScale.SWS_POINT | @SwScale.SWS_BITEXACT,
  )
  let src = @AvUtil.Frame::new()
  let dst = @AvUtil.Frame::new()
  let pixels = packed_rgb24_solid(4, 4, b'\x7F', b'\x00', b'\xFF')
  let out = ctx.scale_packed(src, pixels, dst)
  assert_eq(out.length(), 4 * 4 * 4)
  assert_eq(out[0], b'\x7F')
  assert_eq(out[1], b'\x00')
  assert_eq(out[2], b'\xFF')
  assert_eq(out[3], b'\xFF')
  let last = 4 * 4 * 4 - 4
  assert_eq(out[last], b'\x7F')
  assert_eq(out[last + 3], b'\xFF')
  ctx.close()
  src.close()
  dst.close()
}

///|
test "SwScale: scale_packed rejects planar source formats" {
  let ctx = @SwScale.SwsContext::new(
    8,
    8,
    @SwScale.AV_PIX_FMT_YUV420P,
    8,
    8,
    @SwScale.AV_PIX_FMT_RGB24,
    @SwScale.SWS_POINT,
  )
  let src = @AvUtil.Frame::new()
  let dst = @AvUtil.Frame::new()
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = ctx.scale_packed(src, b"\x00\x00\x00", dst)
    None
  } catch {
    e => Some(e)
  }
  expect_einval(err, "scale_packed of planar YUV")
  ctx.close()
  src.close()
  dst.close()
}

///|
test "SwScale: set_colorspace_details on a closed context raises EINVAL" {
  let ctx = @SwScale.SwsContext::new(
    8,
    8,
    @SwScale.AV_PIX_FMT_RGB24,
    8,
    8,
    @SwScale.AV_PIX_FMT_YUV420P,
    @SwScale.SWS_BILINEAR,
  )
  ctx.close()
  let err : @FfmpegRuntime.FFmpegError? = try {
    ctx.set_colorspace(
      @SwScale.SWS_CS_BT709,
      false,
      @SwScale.SWS_CS_SMPTE240M,
      false,
    )
    None
  } catch {
    e => Some(e)
  }
  expect_einval(err, "colorspace on closed context")
}

///|
test "SwScale: SWS_CS_* constants match libswscale" {
  assert_eq(@SwScale.SWS_CS_ITU709, 1)
  assert_eq(@SwScale.SWS_CS_BT709, 1)
  assert_eq(@SwScale.SWS_CS_FCC, 4)
  assert_eq(@SwScale.SWS_CS_ITU601, 5)
  assert_eq(@SwScale.SWS_CS_BT601, 5)
  assert_eq(@SwScale.SWS_CS_SMPTE170M, 5)
  assert_eq(@SwScale.SWS_CS_SMPTE240M, 7)
  assert_eq(@SwScale.SWS_CS_DEFAULT, 5)
  assert_eq(@SwScale.SWS_CS_BT2020, 9)
  assert_eq(@SwScale.SWS_CS_IDENTITY, 65536)
}
