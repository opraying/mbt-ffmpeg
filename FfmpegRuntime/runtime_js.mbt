///|
// JS/Wasm backend for FfmpegRuntime.
//
// Contract with wasm/bridge.mjs:
//   When the Emscripten-compiled mbt_ffmpeg.wasm module is loaded,
//   wasm/bridge.mjs installs a bridge object on globalThis.__mbt_ffmpeg_wasm
//   exposing:
//     - ready: boolean
//     - allocBytes(bytes: Uint8Array): number
//     - readBytes(ptr: number, len: number): Uint8Array
//     - free(ptr: number): void
//     - errorMessage(code: number): string
//     - call(name: string, ...args: number[]): number
//     - callString(name: string, ...args: number[]): string

///|
extern "js" fn js_wasm_is_ready() -> Bool =
  #| () => !!(globalThis.__mbt_ffmpeg_wasm && globalThis.__mbt_ffmpeg_wasm.ready)

///|
extern "js" fn js_wasm_error_message(code : Int32) -> String =
  #| (code) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (b && b.ready && typeof b.errorMessage === "function") {
  #|     return String(b.errorMessage(code | 0));
  #|   }
  #|   return "";
  #| }

///|
/// Allocate and copy bytes into Wasm linear memory via the bridge.
/// Returns 0 when the bridge is not initialized.
pub extern "js" fn wasm_alloc_bytes(bytes : Bytes) -> Int32 =
  #| (bytes) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.allocBytes !== "function") return 0;
  #|   return b.allocBytes(bytes) | 0;
  #| }

///|
/// Copy len bytes out of Wasm linear memory into a fresh MoonBit Bytes.
pub extern "js" fn wasm_read_bytes(ptr : Int32, len : Int32) -> Bytes =
  #| (ptr, len) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.readBytes !== "function" || len <= 0) {
  #|     return new Uint8Array(0);
  #|   }
  #|   return b.readBytes(ptr | 0, len | 0);
  #| }

///|
/// Free a pointer previously allocated via wasm_alloc_bytes.
pub extern "js" fn wasm_free(ptr : Int32) -> Unit =
  #| (ptr) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (b && b.ready && typeof b.free === "function" && (ptr | 0) !== 0) {
  #|     b.free(ptr | 0);
  #|   }
  #| }

///|
/// Invoke a 0-arg C-ABI export returning int32 on the Wasm bridge.
pub extern "js" fn wasm_call0(name : String) -> Int32 =
  #| (name) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   return b.call(name) | 0;
  #| }

///|
/// Invoke a 1-arg C-ABI export returning int32 on the Wasm bridge.
pub extern "js" fn wasm_call1(name : String, a0 : Int32) -> Int32 =
  #| (name, a0) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   return b.call(name, a0 | 0) | 0;
  #| }

///|
/// Invoke a 2-arg C-ABI export returning int32 on the Wasm bridge.
pub extern "js" fn wasm_call2(name : String, a0 : Int32, a1 : Int32) -> Int32 =
  #| (name, a0, a1) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.call !== "function") return -1347179086;
  #|   return b.call(name, a0 | 0, a1 | 0) | 0;
  #| }

///|
/// Invoke a 0-arg C-ABI export returning a UTF-8 string via the Wasm bridge.
pub extern "js" fn wasm_call_string0(name : String) -> String =
  #| (name) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || typeof b.callString !== "function") return "";
  #|   return String(b.callString(name));
  #| }

///|
fn runtime_averror_eof() -> Int32 {
  -541478725
}

///|
extern "js" fn js_wasm_error_code(name : String, fallback : Int32) -> Int32 =
  #| (name, fallback) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (b && b.ready && typeof b.call === "function") {
  #|     try {
  #|       const v = b.call(name) | 0;
  #|       if (v < 0 && v !== -1347179086) return v;
  #|     } catch (_) {}
  #|   }
  #|   return fallback | 0;
  #| }

///|
fn runtime_averror_eagain() -> Int32 {
  js_wasm_error_code("mbt_wasm_error_eagain", -11)
}

///|
fn runtime_averror_einval() -> Int32 {
  js_wasm_error_code("mbt_wasm_error_einval", -22)
}

///|
fn runtime_averror_enomem() -> Int32 {
  js_wasm_error_code("mbt_wasm_error_enomem", -12)
}

///|
fn runtime_averror_enoent() -> Int32 {
  js_wasm_error_code("mbt_wasm_error_enoent", -2)
}

///|
fn runtime_averror_enosys() -> Int32 {
  js_wasm_error_code("mbt_wasm_error_enosys", -38)
}

///|
fn runtime_averror_invaliddata() -> Int32 {
  -1094995529
}

///|
fn runtime_averror_decoder_not_found() -> Int32 {
  -1128613112
}

///|
fn runtime_averror_demuxer_not_found() -> Int32 {
  -1296385272
}

///|
fn runtime_error_message(code : Int32) -> String {
  let wasm_msg = js_wasm_error_message(code)
  if !wasm_msg.is_empty() {
    return wasm_msg
  }
  if code == AVERROR_NOT_INITIALIZED {
    "FFmpeg Wasm runtime not initialized"
  } else if code == runtime_averror_eof() {
    "End of file"
  } else if code == runtime_averror_eagain() {
    "Resource temporarily unavailable"
  } else if code == runtime_averror_einval() {
    "Invalid argument"
  } else if code == runtime_averror_enomem() {
    "Cannot allocate memory"
  } else if code == runtime_averror_enoent() {
    "No such file or directory"
  } else if code == runtime_averror_enosys() {
    "Function not implemented"
  } else if code == runtime_averror_invaliddata() {
    "Invalid data found when processing input"
  } else if code == runtime_averror_decoder_not_found() {
    "Decoder not found"
  } else if code == runtime_averror_demuxer_not_found() {
    "Demuxer not found"
  } else {
    "Error number \{code} occurred"
  }
}

///|
fn runtime_backend_name() -> String {
  "js-wasm"
}

///|
fn runtime_is_wasm_ready() -> Bool {
  js_wasm_is_ready()
}
