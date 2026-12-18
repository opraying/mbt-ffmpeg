/**
 * wasm/worker.mjs — Zero-dependency Web Worker host for opraying/ffmpeg Wasm.
 *
 * Runs initFfmpegWasm() and user FFmpeg tasks off the browser main thread.
 * Supports Transferable ArrayBuffers for zero-copy media payload passing.
 */
import { initFfmpegWasm, resetFfmpegWasm } from "./bridge.mjs";

const customOps = new Map();

export function registerWorkerOp(name, fn) {
  customOps.set(name, fn);
}

function collectTransferables(value, out = []) {
  if (!value || typeof value !== "object") return out;
  if (value instanceof ArrayBuffer) {
    out.push(value);
  } else if (ArrayBuffer.isView(value) && value.buffer instanceof ArrayBuffer) {
    if (value.byteOffset === 0 && value.byteLength === value.buffer.byteLength) {
      out.push(value.buffer);
    }
  }
  return out;
}

function getBridge() {
  const b = globalThis.__mbt_ffmpeg_wasm;
  if (!b || !b.ready) {
    throw new Error("FFmpeg Wasm worker not initialized; call init() first");
  }
  return b;
}

function runProbe(bytesInput) {
  const b = getBridge();
  const u8 = bytesInput instanceof Uint8Array
    ? bytesInput
    : bytesInput instanceof ArrayBuffer
      ? new Uint8Array(bytesInput)
      : new Uint8Array(bytesInput || 0);
  if (u8.byteLength === 0) {
    throw new Error("probe: empty input bytes");
  }
  const ptr = b.allocBytes(u8);
  if (!ptr) {
    throw new Error("probe: Wasm allocation failed");
  }
  let handle = 0;
  try {
    handle = b.call("mbt_wasm_open_input_bytes", ptr, u8.byteLength, 0, 0) | 0;
  } finally {
    b.free(ptr);
  }
  if (handle <= 0) {
    throw new Error("probe failed: " + b.errorMessage(handle));
  }
  try {
    const formatName = b.callString("mbt_wasm_fmt_format_name", handle);
    const streamCount = b.call1("mbt_wasm_fmt_stream_count", handle) | 0;
    b.call1("mbt_wasm_fmt_duration", handle);
    const lo = b.call0("mbt_wasm_last_i64_lo") >>> 0;
    const hi = b.call0("mbt_wasm_last_i64_hi") | 0;
    const durationUs = Number((BigInt(hi) << 32n) | BigInt(lo));
    const codecName = streamCount > 0
      ? b.callString("mbt_wasm_fmt_stream_codec_name", handle, 0)
      : "";
    return { formatName, streamCount, durationUs, codecName };
  } finally {
    b.call1("mbt_wasm_close_input", handle);
  }
}

export function attachFfmpegWorkerHost(port, options = {}) {
  const loadFactory = options.loadFactory || (async (url) => {
    const mod = await import(url);
    return mod.default || mod;
  });
  const loadTaskModule = options.loadTaskModule || ((url) => import(url));

  const onMessage = async (event) => {
    const msg = event && "data" in event ? event.data : event;
    if (!msg || typeof msg !== "object" || msg.id === undefined) return;
    const { id, type } = msg;
    try {
      let result;
      let transfer = [];
      if (type === "init") {
        const moduleUrl = msg.moduleUrl || "./mbt_ffmpeg.mjs";
        const factory = options.moduleFactory || (await loadFactory(moduleUrl));
        const modOpts = Object.assign({}, msg.moduleOptions || {});
        if (msg.wasmUrl && !modOpts.locateFile) {
          modOpts.locateFile = () => msg.wasmUrl;
        }
        const bridge = await initFfmpegWasm(factory, modOpts);
        if (msg.taskModuleUrl) {
          await loadTaskModule(msg.taskModuleUrl);
        }
        const version = bridge.call0("mbt_wasm_avutil_version") >>> 0;
        const handlesLive = typeof bridge.handlesLive === "function" ? bridge.handlesLive() : 0;
        result = { ready: true, version, handlesLive };
      } else if (type === "probe") {
        const info = runProbe(msg.bytes);
        const b = getBridge();
        result = Object.assign(info, {
          handlesLive: typeof b.handlesLive === "function" ? b.handlesLive() : 0,
        });
      } else if (type === "handlesLive") {
        const b = globalThis.__mbt_ffmpeg_wasm;
        result = b && b.ready && typeof b.handlesLive === "function" ? b.handlesLive() : 0;
      } else if (type === "reset") {
        resetFfmpegWasm();
        result = { ok: true };
      } else if (type === "exec") {
        const { op, payload } = msg;
        if (op === "call") {
          const b = getBridge();
          result = b.call(payload.name, ...(payload.args || []));
        } else if (op === "callString") {
          const b = getBridge();
          result = b.callString(payload.name, ...(payload.args || []));
        } else if (op === "runModule") {
          const mod = await loadTaskModule(payload.moduleUrl);
          const fn = payload.exportName ? mod[payload.exportName] : (mod.default || mod.run);
          if (typeof fn !== "function") {
            throw new Error("runModule: target export is not a function");
          }
          const out = await fn(...(payload.args || []));
          if (out && typeof out === "object" && "result" in out && Array.isArray(out.transfer)) {
            result = out.result;
            transfer = out.transfer;
          } else {
            result = out;
            transfer = collectTransferables(out);
          }
        } else if (customOps.has(op)) {
          const out = await customOps.get(op)(payload, getBridge());
          if (out && typeof out === "object" && "result" in out && Array.isArray(out.transfer)) {
            result = out.result;
            transfer = out.transfer;
          } else {
            result = out;
            transfer = collectTransferables(out);
          }
        } else {
          throw new Error("Unknown worker op: " + op);
        }
      } else {
        throw new Error("Unknown worker message type: " + type);
      }
      port.postMessage({ id, ok: true, result }, transfer);
    } catch (err) {
      port.postMessage({
        id,
        ok: false,
        error: err && err.message ? err.message : String(err),
      });
    }
  };

  if (typeof port.addEventListener === "function") {
    port.addEventListener("message", onMessage);
    if (typeof port.start === "function") port.start();
  } else {
    port.onmessage = onMessage;
  }
  return () => {
    if (typeof port.removeEventListener === "function") {
      port.removeEventListener("message", onMessage);
    } else if (port.onmessage === onMessage) {
      port.onmessage = null;
    }
  };
}

// Auto-attach when loaded directly as a Web Worker.
if (typeof self !== "undefined" && typeof self.postMessage === "function" && typeof window === "undefined") {
  attachFfmpegWorkerHost(self);
}
