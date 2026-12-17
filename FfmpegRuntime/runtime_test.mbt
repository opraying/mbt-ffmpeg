// port-status: accepted

///|
test "FfmpegRuntime: error_message decodes av_strerror text" {
  // AVERROR(EINVAL) == -22 on POSIX; message must be non-empty and stable.
  let msg = @FfmpegRuntime.error_message(-22)
  assert_false(msg.is_empty())
  assert_eq(@FfmpegRuntime.error_message(-22), msg)
  // Unknown codes still produce libav's fallback text rather than "".
  assert_false(@FfmpegRuntime.error_message(-999999).is_empty())
}

///|
test "FfmpegRuntime: check raises FFmpegError only for negative codes" {
  @FfmpegRuntime.check(0)
  @FfmpegRuntime.check(42)
  let err : @FfmpegRuntime.FFmpegError? = try {
    @FfmpegRuntime.check(-22)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, message~)) => {
      assert_eq(code, -22)
      assert_false(message.is_empty())
    }
    None => abort("check(-22) must raise")
  }
  assert_eq(@FfmpegRuntime.check_opt(0), None)
  match @FfmpegRuntime.check_opt(-2) {
    Some(_) => ()
    None => abort("check_opt(-2) must be Some")
  }
}
