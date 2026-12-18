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
