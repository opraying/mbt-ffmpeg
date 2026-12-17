///|
/// Error raised by every fallible `opraying/ffmpeg` binding.
///
/// `code` is the raw libav error number (negative `AVERROR(...)` value,
/// see `https://ffmpeg.org/doxygen/trunk/error_8h.html`); `message` is
/// `av_strerror(code)` decoded as UTF-8.
#derive(Eq, Debug)
pub(all) suberror FFmpegError {
  FFmpegError(code~ : Int32, message~ : String)
}

///|
pub extend FFmpegError with Eq::{equal, not_equal}

///|
pub impl Show for FFmpegError with fn output(self, logger) {
  match self {
    FFmpegError(code~, message~) =>
      logger.write_string("FFmpegError(\{code}): \{message}")
  }
}

///|
pub extend FFmpegError with Show::{output, to_string}

///|
/// `av_strerror(errnum)` as UTF-8 `Bytes` (stack buffer in C, copied out;
/// never a libav-owned string exposed by pointer). See runtime.c.
extern "C" fn mbt_ffmpeg_error_bytes(errnum : Int32) -> Bytes = "mbt_ffmpeg_error_bytes"

///|
/// Human-readable message for a libav error code.
pub fn error_message(code : Int32) -> String {
  @utf8.decode_lossy(mbt_ffmpeg_error_bytes(code))
}

///|
/// Raise `FFmpegError` from a libav return code if it is negative.
///
/// Most libav APIs return `< 0` (`AVERROR(...)`) on failure and `>= 0` on
/// success; `check` encodes exactly that contract. APIs whose success
/// value can legitimately be negative must not use `check`.
pub fn check(code : Int32) -> Unit raise FFmpegError {
  if code < 0 {
    raise FFmpegError(code~, message=error_message(code))
  }
}

///|
/// `Some(msg)` when `code < 0`, else `None`. Non-raising sibling of `check`
/// for callers that prefer values over `raise`.
pub fn check_opt(code : Int32) -> String? {
  if code < 0 {
    Some(error_message(code))
  } else {
    None
  }
}
