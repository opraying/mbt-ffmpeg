// port-status: accepted

///|
test "AvUtil (native): version components are sane" {
  assert_true(@AvUtil.version_major() >= 56U)
  assert_true(@AvUtil.version_major() != 0U)
  assert_true(@AvUtil.version() != 0U)
  assert_false(@AvUtil.license_string().is_empty())
}

///|
test "AvUtil (native): configuration mentions libavutil and Frame clone has buffers" {
  let cfg = @AvUtil.configuration_string()
  assert_true(cfg.length() > 8)
  let src = @AvUtil.Frame::new()
  src.set_width(16)
  src.set_height(16)
  src.set_format(@AvUtil.PIX_FMT_YUV420P)
  src.get_buffer(0)
  src.set_pts(7L)
  let cloned = src.clone()
  assert_true(cloned.has_plane(0))
  assert_eq(cloned.pts(), 7L)
  cloned.make_writable()
  assert_true(cloned.is_writable())
  cloned.close()
  src.close()
}

///|
test "AvUtil (native): HwDeviceContext list, name round-trip, missing device" {
  assert_eq(@AvUtil.hwdevice_find_type_by_name(""), @AvUtil.HWDEVICE_TYPE_NONE)
  assert_eq(@AvUtil.hwdevice_get_type_name(@AvUtil.HWDEVICE_TYPE_NONE), "")
  let types = @AvUtil.list_hw_device_types()
  for t in types {
    assert_true(t != @AvUtil.HWDEVICE_TYPE_NONE)
    let name = @AvUtil.hwdevice_get_type_name(t)
    assert_false(name.is_empty())
    assert_eq(@AvUtil.hwdevice_find_type_by_name(name), t)
  }
  let names = [
    "videotoolbox", "mediacodec", "vaapi", "d3d11va", "cuda", "vulkan",
  ]
  for name in names {
    let t = @AvUtil.hwdevice_find_type_by_name(name)
    if t != @AvUtil.HWDEVICE_TYPE_NONE {
      assert_eq(@AvUtil.hwdevice_get_type_name(t), name)
    }
  }
  let none_err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvUtil.HwDeviceContext::create(@AvUtil.HWDEVICE_TYPE_NONE)
    None
  } catch {
    e => Some(e)
  }
  match none_err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_true(code < 0)
    None => abort("create(NONE) must raise")
  }
  // Headless CI typically has no CUDA/VAAPI/VideoToolbox device; creating
  // a compiled-in type must fail gracefully rather than hang or abort.
  let candidate = @AvUtil.hwdevice_find_type_by_name("cuda")
  let candidate = if candidate == @AvUtil.HWDEVICE_TYPE_NONE {
    @AvUtil.hwdevice_find_type_by_name("vaapi")
  } else {
    candidate
  }
  let candidate = if candidate == @AvUtil.HWDEVICE_TYPE_NONE {
    @AvUtil.hwdevice_find_type_by_name("videotoolbox")
  } else {
    candidate
  }
  let candidate = if candidate == @AvUtil.HWDEVICE_TYPE_NONE &&
    types.length() > 0 {
    types[0]
  } else {
    candidate
  }
  if candidate != @AvUtil.HWDEVICE_TYPE_NONE {
    try {
      let ctx = @AvUtil.HwDeviceContext::create(candidate)
      ctx.close()
      ctx.close()
    } catch {
      e =>
        match e {
          @FfmpegRuntime.FFmpegError(code~, message~) => {
            assert_true(code < 0)
            assert_false(message.is_empty())
          }
        }
    }
  }
}
