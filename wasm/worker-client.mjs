/**
 * wasm/worker-client.mjs — Promise-based client for wasm/worker.mjs.
 */

export function createFfmpegWorkerClient(workerOrUrl, workerOptions = {}) {
  const worker =
    typeof workerOrUrl === "string" || workerOrUrl instanceof URL
      ? new Worker(workerOrUrl, Object.assign({ type: "module" }, workerOptions))
      : workerOrUrl;
  if (!worker || typeof worker.postMessage !== "function") {
    throw new Error("createFfmpegWorkerClient expects a Worker, MessagePort, or module URL");
  }

  let nextId = 1;
  let terminated = false;
  const pending = new Map();

  const onMessage = (event) => {
    const msg = event && "data" in event ? event.data : event;
    if (!msg || typeof msg !== "object" || msg.id === undefined) return;
    const entry = pending.get(msg.id);
    if (!entry) return;
    pending.delete(msg.id);
    if (msg.ok) {
      entry.resolve(msg.result);
    } else {
      entry.reject(new Error(msg.error || "FFmpeg worker error"));
    }
  };

  const onError = (err) => {
    const error = err instanceof Error ? err : new Error(err && err.message ? err.message : "Worker crashed");
    for (const [, entry] of pending) entry.reject(error);
    pending.clear();
  };

  if (typeof worker.addEventListener === "function") {
    worker.addEventListener("message", onMessage);
    worker.addEventListener("error", onError);
    if (typeof worker.start === "function") worker.start();
  } else {
    worker.onmessage = onMessage;
    worker.onerror = onError;
  }

  function request(message, transfer = []) {
    if (terminated) {
      return Promise.reject(new Error("FFmpeg worker has been terminated"));
    }
    const id = nextId++;
    return new Promise((resolve, reject) => {
      pending.set(id, { resolve, reject });
      worker.postMessage(Object.assign({ id }, message), transfer);
    });
  }

  return {
    init(opts = {}) {
      return request({
        type: "init",
        moduleUrl: opts.moduleUrl,
        wasmUrl: opts.wasmUrl,
        moduleOptions: opts.moduleOptions,
        taskModuleUrl: opts.taskModuleUrl,
      });
    },
    probe(bytes, opts = {}) {
      const transfer = [];
      let payload = bytes;
      if (bytes instanceof ArrayBuffer) {
        transfer.push(bytes);
      } else if (ArrayBuffer.isView(bytes)) {
        if (opts.transfer) {
          const buf = bytes.byteOffset === 0 && bytes.byteLength === bytes.buffer.byteLength
            ? bytes.buffer
            : bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
          payload = new Uint8Array(buf);
          transfer.push(buf);
        }
      }
      return request({ type: "probe", bytes: payload }, transfer);
    },
    exec(op, payload = {}, transferables = []) {
      return request({ type: "exec", op, payload }, transferables);
    },
    handlesLive() {
      return request({ type: "handlesLive" });
    },
    reset() {
      return request({ type: "reset" });
    },
    terminate() {
      if (terminated) return;
      terminated = true;
      for (const [, entry] of pending) {
        entry.reject(new Error("FFmpeg worker terminated"));
      }
      pending.clear();
      if (typeof worker.terminate === "function") {
        worker.terminate();
      } else if (typeof worker.close === "function") {
        worker.close();
      }
    },
  };
}
