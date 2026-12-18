// port-status: accepted

///|
test "FfmpegRuntime: error_message decodes av_strerror text" {
  let einval = @FfmpegRuntime.averror_einval()
  let msg = @FfmpegRuntime.error_message(einval)
  assert_false(msg.is_empty())
  assert_eq(@FfmpegRuntime.error_message(einval), msg)
  assert_false(@FfmpegRuntime.error_message(-999999).is_empty())
}

///|
test "FfmpegRuntime: check raises FFmpegError only for negative codes" {
  @FfmpegRuntime.check(0)
  @FfmpegRuntime.check(42)
  let einval = @FfmpegRuntime.averror_einval()
  let err : @FfmpegRuntime.FFmpegError? = try {
    @FfmpegRuntime.check(einval)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => {
      assert_eq(e.code(), einval)
      assert_false(e.message().is_empty())
      assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    }
    None => abort("check(einval) must raise")
  }
  assert_eq(@FfmpegRuntime.check_opt(0), None)
  match @FfmpegRuntime.check_opt(@FfmpegRuntime.averror_enoent()) {
    Some(_) => ()
    None => abort("check_opt(enoent) must be Some")
  }
}

///|
test "FfmpegRuntime: Eof, Again, and ErrorKind classification" {
  let eof = @FfmpegRuntime.averror_eof()
  let again = @FfmpegRuntime.averror_eagain()
  assert_true(@FfmpegRuntime.is_eof(eof))
  assert_false(@FfmpegRuntime.is_eof(again))
  assert_true(@FfmpegRuntime.is_again(again))
  assert_false(@FfmpegRuntime.is_again(eof))
  assert_eq(@FfmpegRuntime.classify_error(eof), @FfmpegRuntime.Eof)
  assert_eq(@FfmpegRuntime.classify_error(again), @FfmpegRuntime.Again)
  assert_eq(
    @FfmpegRuntime.classify_error(@FfmpegRuntime.averror_enomem()),
    @FfmpegRuntime.NoMemory,
  )
  assert_eq(
    @FfmpegRuntime.classify_error(@FfmpegRuntime.averror_invaliddata()),
    @FfmpegRuntime.InvalidData,
  )
  let not_init = @FfmpegRuntime.FFmpegError::not_initialized("open_input")
  assert_eq(not_init.kind(), @FfmpegRuntime.NotInitialized)
  let unsup = @FfmpegRuntime.FFmpegError::unsupported("avdevice")
  assert_eq(unsup.kind(), @FfmpegRuntime.Unsupported)
  let backend = @FfmpegRuntime.backend_name()
  assert_true(backend == "native" || backend == "js-wasm")
}
