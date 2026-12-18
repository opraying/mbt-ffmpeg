// port-status: accepted

///|
test "AvUtil (native): version components are sane" {
  assert_true(@AvUtil.version_major() >= 56U)
  assert_true(@AvUtil.version_major() != 0U)
}
