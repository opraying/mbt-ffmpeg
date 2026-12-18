///|
// JS/Wasm backend for opraying/ffmpeg/AvFormat.

///|
pub struct FormatContext {
  priv mut closed : Bool
}

///|
pub fn open_input(
  _path : Bytes,
) -> FormatContext raise @FfmpegRuntime.FFmpegError {
  if !@FfmpegRuntime.is_wasm_ready() {
    raise @FfmpegRuntime.FFmpegError::not_initialized("AvFormat::open_input")
  }
  { closed: false, }
}

///|
pub fn FormatContext::close(self : FormatContext) -> Unit {
  self.closed = true
}

///|
pub fn FormatContext::stream_count(self : FormatContext) -> Int32 {
  if self.closed {
    0
  } else {
    0
  }
}

///|
pub fn FormatContext::stream_codec_name(
  self : FormatContext,
  _index : Int32,
) -> String? {
  if self.closed {
    None
  } else {
    None
  }
}

///|
pub fn FormatContext::stream_codec_id(
  self : FormatContext,
  _index : Int32,
) -> Int32? {
  if self.closed {
    None
  } else {
    None
  }
}

///|
pub fn FormatContext::stream_media_type(
  self : FormatContext,
  _index : Int32,
) -> Int32? {
  if self.closed {
    None
  } else {
    None
  }
}

///|
pub fn FormatContext::stream_duration(
  self : FormatContext,
  _index : Int32,
) -> Int64? {
  if self.closed {
    None
  } else {
    None
  }
}

///|
pub fn FormatContext::duration(self : FormatContext) -> Int64? {
  if self.closed {
    None
  } else {
    None
  }
}

///|
pub fn FormatContext::find_best_stream(
  self : FormatContext,
  _media_type : Int32,
) -> Int32? {
  if self.closed {
    None
  } else {
    None
  }
}

///|
pub fn FormatContext::read_packet(
  self : FormatContext,
) -> @AvCodec.Packet? raise @FfmpegRuntime.FFmpegError {
  if self.closed {
    return None
  }
  raise @FfmpegRuntime.FFmpegError::not_initialized("AvFormat::read_packet")
}
