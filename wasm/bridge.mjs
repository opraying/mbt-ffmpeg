/**
 * wasm/bridge.mjs — JS/Wasm bridge loader for opraying/ffmpeg (--target js).
 *
 * Usage (Browser / Web Worker / Node):
 *   import createFfmpegModule from "../vendor/wasm/mbt_ffmpeg.mjs";
 *   import { initFfmpegWasm } from "./bridge.mjs";
 *   await initFfmpegWasm(createFfmpegModule);
 *
 * Installs globalThis.__mbt_ffmpeg_wasm consumed by FfmpegRuntime/runtime_js.mbt.
 */

export async function initFfmpegWasm(moduleFactory, moduleOptions = {}) {
  const mod = await moduleFactory(moduleOptions);

  const allocBytes = (bytes) => {
    const u8 = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
    if (u8.length === 0) return 0;
    const ptr = mod._mbt_wasm_malloc(u8.length) | 0;
    if (ptr === 0) return 0;
    mod.HEAPU8.set(u8, ptr);
    return ptr;
  };

  const readBytes = (ptr, len) => {
    if (!ptr || len <= 0) return new Uint8Array(0);
    return mod.HEAPU8.slice(ptr, ptr + len);
  };

  const free = (ptr) => {
    if (ptr) mod._mbt_wasm_free(ptr | 0);
  };

  const errorMessage = (code) => {
    const cap = 256;
    const ptr = mod._mbt_wasm_malloc(cap) | 0;
    if (!ptr) return `Error number ${code} occurred`;
    try {
      mod._mbt_wasm_error_message(code | 0, ptr, cap);
      return mod.UTF8ToString(ptr);
    } finally {
      mod._mbt_wasm_free(ptr);
    }
  };

  const call = (name, ...args) => {
    const fn = mod[`_${name}`];
    if (typeof fn !== "function") {
      throw new Error(`mbt_ffmpeg_wasm export not found: _${name}`);
    }
    return fn(...args) | 0;
  };

  const callString = (name, ...args) => {
    const fn = mod[`_${name}`];
    if (typeof fn !== "function") return "";
    const ptr = fn(...args) | 0;
    return ptr ? mod.UTF8ToString(ptr) : "";
  };

  const bridge = {
    ready: true,
    module: mod,
    allocBytes,
    readBytes,
    free,
    errorMessage,
    call,
    callString,
  };
  globalThis.__mbt_ffmpeg_wasm = bridge;
  return bridge;
}

export function resetFfmpegWasm() {
  delete globalThis.__mbt_ffmpeg_wasm;
}
