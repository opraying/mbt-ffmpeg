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
/// Monotonic generation ID of the active Wasm bridge (0 when not ready).
/// Changes whenever the bridge is re-initialized or handles are reset,
/// allowing resident Frame/Packet handles to detect stale slots safely.
pub extern "js" fn wasm_generation() -> Int32 =
  #| () => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return 0;
  #|   if (typeof b.generation === "number" && (b.generation | 0) !== 0) {
  #|     return b.generation | 0;
  #|   }
  #|   if (!b.__mbt_gen) {
  #|     const seq = ((globalThis.__mbt_gen_seq | 0) + 1) | 0;
  #|     globalThis.__mbt_gen_seq = seq === 0 ? 1 : seq;
  #|     b.__mbt_gen = globalThis.__mbt_gen_seq;
  #|   }
  #|   return b.__mbt_gen | 0;
  #| }

///|
/// Number of currently live slots in the Wasm C-ABI handle table (0 if not ready).
pub extern "js" fn wasm_handles_live() -> Int32 =
  #| () => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return 0;
  #|   if (typeof b.handlesLive === "function") return b.handlesLive() | 0;
  #|   try {
  #|     if (typeof b.call0 === "function") return b.call0("mbt_wasm_handles_live") | 0;
  #|     if (typeof b.call === "function") return b.call("mbt_wasm_handles_live") | 0;
  #|   } catch (_) {}
  #|   return 0;
  #| }

///|
/// Copy len bytes out of Wasm linear memory directly into an existing
/// caller-owned FixedArray[Byte] buffer (starting at offset 0).
pub extern "js" fn wasm_read_bytes_into_fixed(
  ptr : Int32,
  len : Int32,
  dst : FixedArray[Byte],
) -> Unit =
  #| (ptr, len, dst) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || (len | 0) <= 0 || (ptr | 0) === 0) return;
  #|   if (typeof b.readBytesInto === "function") {
  #|     b.readBytesInto(ptr | 0, len | 0, dst);
  #|   } else if (typeof b.readBytes === "function") {
  #|     dst.set(b.readBytes(ptr | 0, len | 0), 0);
  #|   }
  #| }

///|
/// Copy len bytes out of Wasm linear memory directly into an existing
/// caller-owned MoonBit Bytes buffer (starting at offset 0).
pub extern "js" fn wasm_read_bytes_into(
  ptr : Int32,
  len : Int32,
  dst : Bytes,
) -> Unit =
  #| (ptr, len, dst) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || (len | 0) <= 0 || (ptr | 0) === 0) return;
  #|   if (typeof b.readBytesInto === "function") {
  #|     b.readBytesInto(ptr | 0, len | 0, dst);
  #|   } else if (typeof b.readBytes === "function") {
  #|     dst.set(b.readBytes(ptr | 0, len | 0), 0);
  #|   }
  #| }

///|
/// Ensure the bridge's reusable Wasm scratch buffer has at least len bytes
/// and return its pointer (0 when uninitialized or OOM). Pair with
/// wasm_scratch_release (a no-op on real bridges; frees fallback allocs on
/// lightweight mock bridges).
pub extern "js" fn wasm_scratch_alloc(len : Int32) -> Int32 =
  #| (len) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready || (len | 0) <= 0) return 0;
  #|   if (typeof b.scratchAlloc === "function") return b.scratchAlloc(len | 0) | 0;
  #|   if (typeof b.allocBytes === "function") return b.allocBytes(new Uint8Array(len | 0)) | 0;
  #|   return 0;
  #| }

///|
/// Copy bytes into the bridge's reusable Wasm scratch buffer and return its
/// pointer (0 when empty, uninitialized, or OOM). Pair with
/// wasm_scratch_release.
pub extern "js" fn wasm_scratch_write(bytes : Bytes) -> Int32 =
  #| (bytes) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return 0;
  #|   if (typeof b.scratchWrite === "function") return b.scratchWrite(bytes) | 0;
  #|   if (typeof b.allocBytes === "function") return b.allocBytes(bytes) | 0;
  #|   return 0;
  #| }

///|
/// Release a scratch pointer when the active bridge does not support
/// reusable scratch buffers (instant no-op on real bridges).
pub extern "js" fn wasm_scratch_release(ptr : Int32) -> Unit =
  #| (ptr) => {
  #|   if ((ptr | 0) === 0) return;
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return;
  #|   if (typeof b.scratchAlloc === "function") return;
  #|   if (typeof b.free === "function") b.free(ptr | 0);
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
  #|   if (!b || !b.ready) return -1347179086;
  #|   if (typeof b.call0 === "function") return b.call0(name) | 0;
  #|   if (typeof b.call === "function") return b.call(name) | 0;
  #|   return -1347179086;
  #| }

///|
/// Invoke a 1-arg C-ABI export returning int32 on the Wasm bridge.
pub extern "js" fn wasm_call1(name : String, a0 : Int32) -> Int32 =
  #| (name, a0) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return -1347179086;
  #|   if (typeof b.call1 === "function") return b.call1(name, a0 | 0) | 0;
  #|   if (typeof b.call === "function") return b.call(name, a0 | 0) | 0;
  #|   return -1347179086;
  #| }

///|
/// Invoke a 2-arg C-ABI export returning int32 on the Wasm bridge.
pub extern "js" fn wasm_call2(name : String, a0 : Int32, a1 : Int32) -> Int32 =
  #| (name, a0, a1) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return -1347179086;
  #|   if (typeof b.call2 === "function") return b.call2(name, a0 | 0, a1 | 0) | 0;
  #|   if (typeof b.call === "function") return b.call(name, a0 | 0, a1 | 0) | 0;
  #|   return -1347179086;
  #| }

///|
/// Invoke a 3-arg C-ABI export returning int32 on the Wasm bridge.
pub extern "js" fn wasm_call3(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return -1347179086;
  #|   if (typeof b.call3 === "function") return b.call3(name, a0 | 0, a1 | 0, a2 | 0) | 0;
  #|   if (typeof b.call === "function") return b.call(name, a0 | 0, a1 | 0, a2 | 0) | 0;
  #|   return -1347179086;
  #| }

///|
/// Invoke a 4-arg C-ABI export returning int32 on the Wasm bridge.
pub extern "js" fn wasm_call4(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2, a3) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return -1347179086;
  #|   if (typeof b.call4 === "function") return b.call4(name, a0 | 0, a1 | 0, a2 | 0, a3 | 0) | 0;
  #|   if (typeof b.call === "function") return b.call(name, a0 | 0, a1 | 0, a2 | 0, a3 | 0) | 0;
  #|   return -1347179086;
  #| }

///|
/// Invoke a 5-arg C-ABI export returning int32 on the Wasm bridge.
pub extern "js" fn wasm_call5(
  name : String,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  a4 : Int32,
) -> Int32 =
  #| (name, a0, a1, a2, a3, a4) => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b.ready) return -1347179086;
  #|   if (typeof b.call5 === "function") return b.call5(name, a0 | 0, a1 | 0, a2 | 0, a3 | 0, a4 | 0) | 0;
  #|   if (typeof b.call === "function") return b.call(name, a0 | 0, a1 | 0, a2 | 0, a3 | 0, a4 | 0) | 0;
  #|   return -1347179086;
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
  #|   if (b && b.ready) {
  #|     if (typeof b.errorCode === "function") {
  #|       return b.errorCode(name, fallback | 0) | 0;
  #|     }
  #|     if (typeof b.call === "function") {
  #|       try {
  #|         const v = b.call(name) | 0;
  #|         if (v < 0 && v !== -1347179086) return v;
  #|       } catch (_) {}
  #|     }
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
