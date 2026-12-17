// port-status: smoke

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
