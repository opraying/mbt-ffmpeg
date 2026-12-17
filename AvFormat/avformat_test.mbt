// port-status: smoke

///|
test "AvFormat: open_input raises FFmpegError for a missing file" {
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ctx = @AvFormat.open_input(
      @utf8.encode("/nonexistent/mbt-ffmpeg-probe-missing.wav"),
    )
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, message~)) => {
      assert_true(code < 0)
      assert_false(message.is_empty())
    }
    None => abort("open_input on a missing file must raise")
  }
}

///|
test "AvFormat: open_input rejects interior-NUL paths" {
  let path : Bytes = [97, 0, 98]
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ctx = @AvFormat.open_input(path)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("interior-NUL path must raise EINVAL")
  }
}
