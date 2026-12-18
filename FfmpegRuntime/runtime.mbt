///|
// port-status: accepted
//
// Shared runtime for opraying/ffmpeg (native + js):
//   - FFmpegError(code~, message~) and ErrorKind structured classification
//   - canonical AVERROR_* code accessors (averror_eof, averror_eagain, ...)
//   - error_message, check, check_opt, is_eof, is_again
//   - backend inspection (backend_name, is_wasm_ready)

///|
/// Structured classification of an FFmpegError code, mirroring
/// rust-ffmpeg's util::Error variants without losing the raw AVERROR code.
#derive(Eq, Debug)
pub(all) enum ErrorKind {
  Eof
  Again
  InvalidArg
  NoMemory
  NotFound
  InvalidData
  NotInitialized
  Unsupported
  Other
}

///|
pub extend ErrorKind with Eq::{equal, not_equal}

///|
pub impl Show for ErrorKind with fn output(self, logger) {
  let s = match self {
    Eof => "Eof"
    Again => "Again"
    InvalidArg => "InvalidArg"
    NoMemory => "NoMemory"
    NotFound => "NotFound"
    InvalidData => "InvalidData"
    NotInitialized => "NotInitialized"
    Unsupported => "Unsupported"
    Other => "Other"
  }
  logger.write_string(s)
}

///|
pub extend ErrorKind with Show::{output, to_string}

///|
/// Error raised by every fallible opraying/ffmpeg binding.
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
/// Sentinel negative error code indicating the JS/Wasm FFmpeg module has
/// not been initialized yet (call initFfmpegWasm() from wasm/bridge.mjs).
pub const AVERROR_NOT_INITIALIZED : Int32 = -1347179086

///|
/// Canonical AVERROR_EOF for the active backend.
pub fn averror_eof() -> Int32 {
  runtime_averror_eof()
}

///|
/// Canonical AVERROR(EAGAIN) for the active backend.
pub fn averror_eagain() -> Int32 {
  runtime_averror_eagain()
}

///|
/// Canonical AVERROR(EINVAL) for the active backend.
pub fn averror_einval() -> Int32 {
  runtime_averror_einval()
}

///|
/// Canonical AVERROR(ENOMEM) for the active backend.
pub fn averror_enomem() -> Int32 {
  runtime_averror_enomem()
}

///|
/// Canonical AVERROR(ENOENT) for the active backend.
pub fn averror_enoent() -> Int32 {
  runtime_averror_enoent()
}

///|
/// Canonical AVERROR(ENOSYS) for the active backend.
pub fn averror_enosys() -> Int32 {
  runtime_averror_enosys()
}

///|
/// Canonical AVERROR_INVALIDDATA for the active backend.
pub fn averror_invaliddata() -> Int32 {
  runtime_averror_invaliddata()
}

///|
/// Whether code equals AVERROR_EOF.
pub fn is_eof(code : Int32) -> Bool {
  code == averror_eof()
}

///|
/// Whether code equals AVERROR(EAGAIN).
pub fn is_again(code : Int32) -> Bool {
  code == averror_eagain()
}

///|
/// Classify a raw negative libav error code into ErrorKind.
pub fn classify_error(code : Int32) -> ErrorKind {
  if code == AVERROR_NOT_INITIALIZED {
    NotInitialized
  } else if code == averror_eof() {
    Eof
  } else if code == averror_eagain() {
    Again
  } else if code == averror_einval() {
    InvalidArg
  } else if code == averror_enomem() {
    NoMemory
  } else if code == averror_enoent() ||
    code == runtime_averror_decoder_not_found() ||
    code == runtime_averror_demuxer_not_found() {
    NotFound
  } else if code == averror_invaliddata() {
    InvalidData
  } else if code == averror_enosys() {
    Unsupported
  } else {
    Other
  }
}

///|
/// Raw negative AVERROR integer code carried by this error.
pub fn FFmpegError::code(self : FFmpegError) -> Int32 {
  match self {
    FFmpegError(code~, ..) => code
  }
}

///|
/// Human-readable message carried by this error.
pub fn FFmpegError::message(self : FFmpegError) -> String {
  match self {
    FFmpegError(message~, ..) => message
  }
}

///|
/// Structured classification of this error.
pub fn FFmpegError::kind(self : FFmpegError) -> ErrorKind {
  classify_error(self.code())
}

///|
/// Whether this error represents AVERROR_EOF.
pub fn FFmpegError::is_eof(self : FFmpegError) -> Bool {
  is_eof(self.code())
}

///|
/// Whether this error represents AVERROR(EAGAIN).
pub fn FFmpegError::is_again(self : FFmpegError) -> Bool {
  is_again(self.code())
}

///|
/// Construct an FFmpegError reporting that the JS/Wasm FFmpeg runtime
/// has not been initialized yet.
pub fn FFmpegError::not_initialized(op : String) -> FFmpegError {
  FFmpegError(
    code=AVERROR_NOT_INITIALIZED,
    message="FFmpeg Wasm runtime not initialized for \{op}; load wasm/bridge.mjs first",
  )
}

///|
/// Construct an FFmpegError reporting an operation unsupported on the
/// current target/build.
pub fn FFmpegError::unsupported(op : String) -> FFmpegError {
  FFmpegError(
    code=averror_enosys(),
    message="FFmpeg operation unsupported on \{backend_name()}: \{op}",
  )
}

///|
/// Human-readable message for a libav error code.
pub fn error_message(code : Int32) -> String {
  runtime_error_message(code)
}

///|
/// Raise FFmpegError from a libav return code if it is negative.
pub fn check(code : Int32) -> Unit raise FFmpegError {
  if code < 0 {
    raise FFmpegError(code~, message=error_message(code))
  }
}

///|
/// Some(msg) when code < 0, else None.
pub fn check_opt(code : Int32) -> String? {
  if code < 0 {
    Some(error_message(code))
  } else {
    None
  }
}

///|
/// Active runtime backend name: "native" or "js-wasm".
pub fn backend_name() -> String {
  runtime_backend_name()
}

///|
/// Whether the underlying FFmpeg engine is ready to execute C-backed calls.
pub fn is_wasm_ready() -> Bool {
  runtime_is_wasm_ready()
}
