///|
// JS/Wasm backend for opraying/ffmpeg/AvDevice.
//
// C-backed operations go through `globalThis.__mbt_ffmpeg_wasm` (see
// FfmpegRuntime/runtime_js.mbt). When the bridge is not loaded:
//   - version/configuration/license use pure-JS fallbacks
//   - `register_all()` is a no-op (idempotent / safe)
//   - device listing returns empty arrays (`find_*` → `None`)
// Missing Wasm exports (coordinator has not yet wired libavdevice into
// `wasm/mbt_ffmpeg_wasm.c`) are treated the same as an uninitialized
// bridge: empty lists and version 0 / config fallback.

///|
fn avdevice_call0(name : String) -> Int32 {
  @FfmpegRuntime.wasm_call0(name)
}

///|
fn avdevice_call1(name : String, a0 : Int32) -> Int32 {
  @FfmpegRuntime.wasm_call1(name, a0)
}

///|
fn avdevice_call2(name : String, a0 : Int32, a1 : Int32) -> Int32 {
  @FfmpegRuntime.wasm_call2(name, a0, a1)
}

///|
fn avdevice_call_string0(name : String) -> String {
  @FfmpegRuntime.wasm_call_string0(name)
}

///|
extern "js" fn js_wasm_call_string2(
  name : String,
  a0 : Int32,
  a1 : Int32,
) -> String =
  #| (name, a0, a1) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.callString !== "function") return "";
  #|   try { return String(b.callString(name, a0 | 0, a1 | 0)); }
  #|   catch { return ""; }
  #| }

///|
fn avdevice_version() -> UInt32 {
  if @FfmpegRuntime.is_wasm_ready() {
    let v = avdevice_call0("mbt_wasm_avdevice_version")
    if v == @FfmpegRuntime.AVERROR_NOT_INITIALIZED || v <= 0 {
      return 0U
    }
    return v.reinterpret_as_uint()
  }
  0U
}

///|
pub fn configuration() -> Bytes {
  if @FfmpegRuntime.is_wasm_ready() {
    let s = avdevice_call_string0("mbt_wasm_avdevice_configuration")
    if !s.is_empty() {
      return @utf8.encode(s)
    }
  }
  @utf8.encode("js-wasm (uninitialized)")
}

///|
pub fn license() -> Bytes {
  if @FfmpegRuntime.is_wasm_ready() {
    let s = avdevice_call_string0("mbt_wasm_avdevice_license")
    if !s.is_empty() {
      return @utf8.encode(s)
    }
  }
  @utf8.encode("js-wasm (uninitialized)")
}

///|
/// Idempotent `avdevice_register_all()` via Wasm when the bridge is
/// ready; a no-op when it is not (never raises).
pub fn register_all() -> Unit {
  if @FfmpegRuntime.is_wasm_ready() {
    ignore(avdevice_call0("mbt_wasm_avdevice_register_all"))
  }
}

///|
fn list_devices(kind : Int32) -> Array[DeviceInfo] {
  if !@FfmpegRuntime.is_wasm_ready() {
    return []
  }
  register_all()
  let n = avdevice_call1("mbt_wasm_avdevice_count", kind)
  if n <= 0 {
    return []
  }
  let out : Array[DeviceInfo] = []
  let mut i = 0
  while i < n {
    let name = js_wasm_call_string2("mbt_wasm_avdevice_name", kind, i)
    if name.length() == 0 {
      i = i + 1
      continue
    }
    let long_name = js_wasm_call_string2("mbt_wasm_avdevice_long_name", kind, i)
    let flags = avdevice_call2("mbt_wasm_avdevice_flags", kind, i)
    let flags_i = if flags == @FfmpegRuntime.AVERROR_NOT_INITIALIZED {
      0
    } else {
      flags
    }
    out.push(DeviceInfo::from_meta(name, long_name, flags_i))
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
