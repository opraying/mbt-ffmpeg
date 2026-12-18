///|
// Native backend for opraying/ffmpeg/AvDevice (libavdevice C glue).

///|
extern "C" fn avdevice_version() -> UInt32 = "avdevice_version"

///|
extern "C" fn mbt_avdevice_configuration_bytes() -> Bytes = "mbt_avdevice_configuration_bytes"

///|
extern "C" fn mbt_avdevice_license_bytes() -> Bytes = "mbt_avdevice_license_bytes"

///|
extern "C" fn mbt_avdevice_register_all() -> Unit = "mbt_avdevice_register_all"

///|
#borrow(metabuf)
extern "C" fn mbt_avdevice_name_at(
  kind : Int32,
  index : Int32,
  metabuf : FixedArray[Int32],
) -> Bytes = "mbt_avdevice_name_at"

///|
extern "C" fn mbt_avdevice_long_name_at(kind : Int32, index : Int32) -> Bytes = "mbt_avdevice_long_name_at"

///|
/// The `--prefix`/configure string FFmpeg was built with, as UTF-8 bytes.
pub fn configuration() -> Bytes {
  mbt_avdevice_configuration_bytes()
}

///|
/// libavdevice license string as UTF-8 bytes.
pub fn license() -> Bytes {
  mbt_avdevice_license_bytes()
}

///|
/// Idempotent wrapper around `avdevice_register_all()`. Safe to call
/// repeatedly; a no-op on FFmpeg 4.0+ where devices auto-register.
pub fn register_all() -> Unit {
  mbt_avdevice_register_all()
}

///|
fn list_devices(kind : Int32) -> Array[DeviceInfo] {
  register_all()
  let out : Array[DeviceInfo] = []
  let mut i = 0
  while true {
    let metabuf : FixedArray[Int32] = FixedArray::make(2, 0)
    let name_b = mbt_avdevice_name_at(kind, i, metabuf)
    if metabuf[0] == 0 {
      break
    }
    let name = @utf8.decode_lossy(name_b)
    if name.length() == 0 {
      i = i + 1
      continue
    }
    let long_name = @utf8.decode_lossy(mbt_avdevice_long_name_at(kind, i))
    out.push(DeviceInfo::from_meta(name, long_name, metabuf[1]))
    i = i + 1
  }
  out
}

///|
/// Input audio device formats (`av_input_audio_device_next`).
pub fn input_audio_devices() -> Array[DeviceInfo] {
  list_devices(kind_input_audio())
}

///|
/// Input video device formats (`av_input_video_device_next`).
pub fn input_video_devices() -> Array[DeviceInfo] {
  list_devices(kind_input_video())
}

///|
/// Output audio device formats (`av_output_audio_device_next`).
pub fn output_audio_devices() -> Array[DeviceInfo] {
  list_devices(kind_output_audio())
}

///|
/// Output video device formats (`av_output_video_device_next`).
pub fn output_video_devices() -> Array[DeviceInfo] {
  list_devices(kind_output_video())
}
