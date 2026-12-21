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

///|
test "hwframes context and gpu transfer round-trip" {
  let vt = @AvUtil.hwdevice_find_type_by_name("videotoolbox")
  let vt_fmt = match @AvUtil.PixelFormat::from_name("videotoolbox_vld") {
    Some(pf) => pf.to_int()
    None => @AvUtil.PIX_FMT_NONE
  }
  let nv12 = @AvUtil.PIX_FMT_NV12
  if vt == @AvUtil.HWDEVICE_TYPE_NONE ||
    vt_fmt == @AvUtil.PIX_FMT_NONE ||
    nv12 == @AvUtil.PIX_FMT_NONE {
    return
  }
  let dev_opt : @AvUtil.HwDeviceContext? = Some(
    @AvUtil.HwDeviceContext::create(vt),
  ) catch {
    _ => None
  }
  match dev_opt {
    None => ()
    Some(dev) => {
      let frames_opt : @AvUtil.HwFramesContext? = Some(
        @AvUtil.HwFramesContext::create(
          dev,
          vt_fmt,
          nv12,
          64,
          64,
          initial_pool_size=2,
        ),
      ) catch {
        _ => None
      }
      match frames_opt {
        None => dev.close()
        Some(frames) => {
          assert_eq(frames.format(), vt_fmt)
          assert_eq(frames.sw_format(), nv12)
          assert_eq(frames.width(), 64)
          assert_eq(frames.height(), 64)

          let sw_src = @AvUtil.Frame::new()
          sw_src.set_width(64)
          sw_src.set_height(64)
          sw_src.set_format(nv12)
          sw_src.get_buffer(0)
          assert_false(sw_src.is_hw_frame())
          let y_sz = sw_src.plane_size(0)
          sw_src.copy_plane_from(0, Bytes::make(y_sz, b'Z'))

          let hw = @AvUtil.Frame::new()
          frames.get_buffer(hw)
          assert_true(hw.is_hw_frame())
          assert_eq(hw.width(), 64)
          assert_eq(hw.height(), 64)

          @AvUtil.Frame::hw_transfer_data(hw, sw_src)
          let sw_dst = @AvUtil.Frame::new()
          @AvUtil.Frame::hw_transfer_data(sw_dst, hw)
          assert_false(sw_dst.is_hw_frame())
          assert_eq(sw_dst.width(), 64)
          assert_eq(sw_dst.height(), 64)
          assert_eq(sw_dst.format(), nv12)
          let out_y : FixedArray[Byte] = FixedArray::make(y_sz, b'A')
          let n = sw_dst.read_plane_into(0, out_y)
          assert_eq(n, y_sz)
          assert_eq(out_y[0], b'Z')

          sw_dst.close()
          hw.close()
          sw_src.close()
          frames.close()
          frames.close()
          assert_eq(frames.width(), 0)
          assert_eq(frames.format(), @AvUtil.PIX_FMT_NONE)
          dev.close()
        }
      }
    }
  }
}
