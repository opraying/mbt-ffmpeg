// port-status: accepted

///|
test "AvUtil: version components are sane" {
  // FFmpeg 4.x-9.x all ship libavutil >= 56; guard against link mixups
  // (e.g. accidentally resolving a different prefix's library).
  assert_true(@AvUtil.version_major() >= 56U)
  assert_true(@AvUtil.version_major() != 0U)
}

///|
test "AvUtil: configuration string is a copied non-empty string" {
  let s = @AvUtil.configuration_string()
  assert_false(s.is_empty())
  assert_eq(@AvUtil.configuration_string(), s)
}

///|
test "AvUtil: error_message passthrough works" {
  assert_false(@AvUtil.error_message(-22).is_empty())
}

///|
test "AvUtil: rescale_q matches rational arithmetic" {
  // 1s in microseconds -> 1s in 1/1000 units == 1000.
  assert_eq(@AvUtil.rescale_from_microseconds(1_000_000L, 1L, 1000L), 1000L)
  // Identity rescale.
  assert_eq(@AvUtil.rescale_q(42L, 1L, 25L, 1L, 25L), 42L)
  // One frame at 1/25 (0.04s) -> microseconds == 40000.
  assert_eq(
    @AvUtil.rescale_q(
      1L,
      1L,
      25L,
      @AvUtil.AV_TIME_BASE_Q_NUM,
      @AvUtil.AV_TIME_BASE_Q_DEN,
    ),
    40_000L,
  )
}

///|
test "AvUtil: Rational struct integrates with rescale_q" {
  let q25 = @AvUtil.Rational::new(1L, 25L)
  assert_true(q25.is_valid())
  assert_false(@AvUtil.Rational::new(1L, 0L).is_valid())
  assert_eq(q25.rescale(1L, @AvUtil.time_base_q()), 40_000L)
  assert_eq(@AvUtil.rescale_q_rational(42L, q25, q25), 42L)
  assert_eq(
    @AvUtil.time_base_q(),
    @AvUtil.Rational::new(
      @AvUtil.AV_TIME_BASE_Q_NUM,
      @AvUtil.AV_TIME_BASE_Q_DEN,
    ),
  )
}

///|
test "AvUtil: Frame alloc defaults and field setters round-trip" {
  let frame = @AvUtil.Frame::new()
  assert_false(frame.is_closed())
  assert_eq(frame.width(), 0)
  assert_eq(frame.height(), 0)
  assert_eq(frame.format(), @AvUtil.PIX_FMT_NONE)
  assert_eq(frame.nb_samples(), 0)
  assert_eq(frame.sample_rate(), 0)
  // No buffers allocated yet: plane 0 is NULL with a 0 stride.
  assert_true(frame.plane_data(0).is_null())
  assert_eq(frame.plane_linesize(0), 0)

  frame.set_width(640)
  frame.set_height(360)
  frame.set_format(@AvUtil.PIX_FMT_YUV420P)
  frame.set_nb_samples(1024)
  frame.set_sample_rate(48000)
  assert_eq(frame.width(), 640)
  assert_eq(frame.height(), 360)
  assert_eq(frame.format(), @AvUtil.PIX_FMT_YUV420P)
  assert_eq(frame.nb_samples(), 1024)
  assert_eq(frame.sample_rate(), 48000)
  frame.close()
}

///|
test "AvUtil: Frame close is idempotent and reads as empty afterwards" {
  let frame = @AvUtil.Frame::new()
  frame.set_width(320)
  frame.set_format(@AvUtil.PIX_FMT_RGB24)
  frame.close()
  frame.close()
  assert_true(frame.is_closed())
  assert_eq(frame.width(), 0)
  assert_eq(frame.format(), @AvUtil.PIX_FMT_NONE)
  assert_true(frame.plane_data(0).is_null())
  // Setters/unref on a closed frame are safe no-ops (slot stays NULL).
  frame.set_width(1)
  frame.unref()
  assert_eq(frame.width(), 0)
}

///|
test "AvUtil: Frame get_buffer allocates planes for plane accessors" {
  let frame = @AvUtil.Frame::new()
  frame.set_width(64)
  frame.set_height(48)
  frame.set_format(@AvUtil.PIX_FMT_YUV420P)
  frame.get_buffer(0)
  assert_false(frame.plane_data(0).is_null())
  assert_false(frame.plane_data(1).is_null())
  assert_true(frame.plane_linesize(0) >= 64)
  // Index outside 0..<AV_NUM_DATA_POINTERS reads as empty.
  assert_true(frame.plane_data(@AvUtil.AV_NUM_DATA_POINTERS).is_null())
  assert_eq(frame.plane_linesize(-1), 0)
  frame.close()
}

///|
test "AvUtil: Frame ref_from copies fields and unref releases them" {
  let src = @AvUtil.Frame::new()
  src.set_width(1920)
  src.set_height(1080)
  src.set_format(@AvUtil.PIX_FMT_NV12)
  src.get_buffer(0)
  let dst = @AvUtil.Frame::new()
  dst.ref_from(src)
  assert_eq(dst.width(), 1920)
  assert_eq(dst.height(), 1080)
  assert_eq(dst.format(), @AvUtil.PIX_FMT_NV12)
  // av_frame_unref drops the refs/props but keeps both allocations alive.
  dst.unref()
  assert_eq(dst.width(), 0)
  assert_false(dst.is_closed())
  assert_false(src.is_closed())
  assert_eq(src.width(), 1920)
  dst.close()
  src.close()
}

///|
test "AvUtil: Frame make_writable unshares a refcounted frame" {
  let src = @AvUtil.Frame::new()
  src.set_width(64)
  src.set_height(64)
  src.set_format(@AvUtil.PIX_FMT_RGB24)
  src.get_buffer(0)
  let frame = @AvUtil.Frame::new()
  frame.ref_from(src)
  // Shared buffers are not writable until make_writable unshares them.
  frame.make_writable()
  assert_true(frame.is_writable())
  frame.close()
  src.close()
}

///|
test "AvUtil: Dictionary set/get round-trip, overwrite, count" {
  let dict = @AvUtil.Dictionary::new()
  assert_eq(dict.count(), 0)
  assert_eq(dict.get("title"), None)

  dict.set("title", "probe")
  dict.set("artist", "mbt")
  assert_eq(dict.count(), 2)
  assert_eq(dict.get("title"), Some("probe"))
  assert_eq(dict.get("artist"), Some("mbt"))
  assert_eq(dict.get("missing"), None)

  // Overwrite keeps a single entry; an empty value stays present.
  dict.set("title", "probe-v2")
  dict.set("empty", "")
  assert_eq(dict.count(), 3)
  assert_eq(dict.get("title"), Some("probe-v2"))
  assert_eq(dict.get("empty"), Some(""))
  dict.close()
}

///|
test "AvUtil: Dictionary close is idempotent and empties lookups" {
  let dict = @AvUtil.Dictionary::new()
  dict.set("k", "v")
  dict.close()
  dict.close()
  assert_eq(dict.count(), 0)
  assert_eq(dict.get("k"), None)
}
