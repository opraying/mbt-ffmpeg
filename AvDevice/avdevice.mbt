///|
// port-status: accepted
//
// libavdevice (`opraying/ffmpeg/AvDevice`) — native + js shared surface.
//
// - **Overlay**: rust-ffmpeg `ffmpeg-next::device` shape — version /
//   configuration / license introspection, idempotent `register_all()`,
//   and device-format enumeration (`device::{input,output}::{audio,video}`)
//   as copied `DeviceInfo` values (never raw `AVInputFormat*` /
//   `AVOutputFormat*` pointers).
//
// No raw pointers in public signatures. Headless hosts may enumerate
// zero devices; a non-empty `name` is required of every returned entry.

///|
/// `LIBAVDEVICE_VERSION_INT` of the linked (or Wasm) libavdevice.
pub fn version() -> UInt32 {
  avdevice_version()
}

///|
/// Major version component of `LIBAVDEVICE_VERSION_INT`.
pub fn version_major() -> UInt32 {
  (avdevice_version() >> 16) & 0xFFU
}

///|
/// Minor version component of `LIBAVDEVICE_VERSION_INT`.
pub fn version_minor() -> UInt32 {
  (avdevice_version() >> 8) & 0xFFU
}

///|
/// Micro version component of `LIBAVDEVICE_VERSION_INT`.
pub fn version_micro() -> UInt32 {
  avdevice_version() & 0xFFU
}

///|
/// `configuration()` decoded as a MoonBit `String`.
pub fn configuration_string() -> String {
  @utf8.decode_lossy(configuration())
}

///|
/// `license()` decoded as a MoonBit `String`.
pub fn license_string() -> String {
  @utf8.decode_lossy(license())
}

///|
/// `error_message` passthrough (av_strerror lives in libavutil).
pub fn error_message(code : Int32) -> String {
  @FfmpegRuntime.error_message(code)
}

///|
/// `AVFMT_NOFILE` (0x0001) — typical of libavdevice (de)muxers, which
/// use their own I/O instead of a file `AVIOContext`.
pub const FLAG_NOFILE : Int32 = 1

///|
/// Device-format kind for C/Wasm enumeration (input audio).
fn kind_input_audio() -> Int32 {
  0
}

///|
/// Device-format kind for C/Wasm enumeration (input video).
fn kind_input_video() -> Int32 {
  1
}

///|
/// Device-format kind for C/Wasm enumeration (output audio).
fn kind_output_audio() -> Int32 {
  2
}

///|
/// Device-format kind for C/Wasm enumeration (output video).
fn kind_output_video() -> Int32 {
  3
}

///|
/// Copied libavdevice format metadata (`AVInputFormat` / `AVOutputFormat`).
/// Process-static C objects are never wrapped as owning handles.
pub struct DeviceInfo {
  priv name : String
  priv long_name : String
  priv flags : Int32
}

///|
fn DeviceInfo::from_meta(
  name : String,
  long_name : String,
  flags : Int32,
) -> DeviceInfo {
  { name, long_name, flags, }
}

///|
/// Short name (`AVInputFormat.name` / `AVOutputFormat.name`), possibly a
/// comma-separated alias list such as `"video4linux2,v4l2"`.
pub fn DeviceInfo::name(self : DeviceInfo) -> String {
  self.name
}

///|
/// Human-readable name (`long_name`; empty when the C field is NULL).
pub fn DeviceInfo::long_name(self : DeviceInfo) -> String {
  self.long_name
}

///|
/// `AVFMT_*` bitmask (`AVInputFormat.flags` / `AVOutputFormat.flags`).
pub fn DeviceInfo::flags(self : DeviceInfo) -> Int32 {
  self.flags
}

///|
fn device_name_matches(device_name : String, query : String) -> Bool {
  if query.length() == 0 {
    return false
  }
  if device_name == query {
    return true
  }
  let wrapped = ",\{device_name},"
  let needle = ",\{query},"
  wrapped.contains(needle)
}

///|
fn find_named(devices : Array[DeviceInfo], name : String) -> DeviceInfo? {
  for d in devices {
    if device_name_matches(d.name(), name) {
      return Some(d)
    }
  }
  None
}

///|
/// Look up an input device format by short name or alias (`pulse`,
/// `v4l2`, `lavfi`, …). Searches audio then video. Empty `name` is
/// `None`.
pub fn find_input_device(name : String) -> DeviceInfo? {
  if name.length() == 0 {
    return None
  }
  match find_named(input_audio_devices(), name) {
    Some(d) => Some(d)
    None => find_named(input_video_devices(), name)
  }
}

///|
/// Look up an output device format by short name or alias. Searches
/// audio then video. Empty `name` is `None`.
pub fn find_output_device(name : String) -> DeviceInfo? {
  if name.length() == 0 {
    return None
  }
  match find_named(output_audio_devices(), name) {
    Some(d) => Some(d)
    None => find_named(output_video_devices(), name)
  }
}
