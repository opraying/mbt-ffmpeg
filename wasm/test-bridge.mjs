#!/usr/bin/env node
/**
 * End-to-end JS bridge verification for opraying/ffmpeg.
 *
 * 1. Zero-drift: every `mbt_wasm_*` hook string in *_js.mbt is exported by
 *    wasm/mbt_ffmpeg_wasm.c and listed in wasm/bridge.mjs WASM_C_EXPORTS.
 * 2. FfmpegRuntime runtime_js.mbt object keys exist on the installed bridge.
 * 3. createMbtFfmpegWasmBridge(mockModule) exercises alloc/call/callString
 *    and named handle helpers against a mock Wasm exports object.
 * 4. If `emcc` is on PATH, compile wasm/mbt_ffmpeg_wasm.c to confirm the
 *    Emscripten keep-alive path still type-checks (no full FFmpeg link).
 */
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO = path.resolve(__dirname, "..");

const {
  createMbtFfmpegWasmBridge,
  resetFfmpegWasm,
  WASM_C_EXPORTS,
  BRIDGE_RUNTIME_KEYS,
} = await import(pathToFileURL(path.join(__dirname, "bridge.mjs")).href);

let failed = 0;
function ok(cond, msg) {
  if (cond) {
    console.log(`  ok  ${msg}`);
  } else {
    failed++;
    console.error(`  FAIL ${msg}`);
  }
}

function read(rel) {
  return fs.readFileSync(path.join(REPO, rel), "utf8");
}

function listJsMbt() {
  const dirs = [
    "FfmpegRuntime",
    "AvUtil",
    "AvCodec",
    "AvFormat",
    "SwScale",
    "SwResample",
    "AvFilter",
    "AvDevice",
  ];
  const files = [];
  for (const d of dirs) {
    const dir = path.join(REPO, d);
    if (!fs.existsSync(dir)) continue;
    for (const name of fs.readdirSync(dir)) {
      if (name.endsWith("_js.mbt") || name.endsWith("_js_test.mbt")) {
        files.push(path.join(d, name));
      }
    }
  }
  return files;
}

function hooksFromJs() {
  const re = /"mbt_wasm_[A-Za-z0-9_]+"/g;
  const found = new Set();
  for (const rel of listJsMbt()) {
    const text = read(rel);
    for (const m of text.matchAll(re)) {
      found.add(m[0].slice(1, -1));
    }
  }
  return found;
}

function runtimeKeysFromJs() {
  const text = read("FfmpegRuntime/runtime_js.mbt");
  const keys = new Set();
  for (const m of text.matchAll(/b\.(\w+)/g)) keys.add(m[1]);
  for (const m of text.matchAll(
    /__mbt_ffmpeg_wasm\.(\w+)/g,
  )) {
    keys.add(m[1]);
  }
  keys.delete("ready");
  keys.add("ready");
  return keys;
}

function exportsFromC() {
  const sources = ["wasm/mbt_ffmpeg_wasm.c", "wasm/mbt_ffmpeg_wasm.generated.c"];
  const re =
    /EMSCRIPTEN_KEEPALIVE\s+(?:const\s+char\s*\*|uint32_t|int32_t|void\s*\*|void)\s*(\w+)\s*\(/g;
  const names = [];
  for (const rel of sources) {
    const full = path.join(REPO, rel);
    if (!fs.existsSync(full)) continue;
    const text = read(rel);
    for (const m of text.matchAll(re)) names.push(m[1]);
  }
  return names;
}

console.log("== hook drift ==");
const jsHooks = hooksFromJs();
const cExports = exportsFromC();
const cSet = new Set(cExports);
const bridgeSet = new Set(WASM_C_EXPORTS);

ok(cExports.length > 0, `parsed ${cExports.length} C exports`);
ok(
  cExports.length === WASM_C_EXPORTS.length,
  `C export count ${cExports.length} == WASM_C_EXPORTS ${WASM_C_EXPORTS.length}`,
);

const cOnly = cExports.filter((n) => !bridgeSet.has(n));
const bridgeOnly = WASM_C_EXPORTS.filter((n) => !cSet.has(n));
ok(cOnly.length === 0, `no C exports missing from bridge.mjs (${cOnly.join(", ")})`);
ok(
  bridgeOnly.length === 0,
  `no WASM_C_EXPORTS missing from C (${bridgeOnly.join(", ")})`,
);

const missingInC = [...jsHooks].filter((n) => !cSet.has(n));
const missingInBridge = [...jsHooks].filter((n) => !bridgeSet.has(n));
ok(
  jsHooks.size > 0,
  `parsed ${jsHooks.size} *_js.mbt hooks: ${[...jsHooks].sort().join(", ")}`,
);
ok(
  missingInC.length === 0,
  `every *_js.mbt hook is a C export (${missingInC.join(", ")})`,
);
ok(
  missingInBridge.length === 0,
  `every *_js.mbt hook is in WASM_C_EXPORTS (${missingInBridge.join(", ")})`,
);

console.log("== runtime object keys ==");
const rtKeys = runtimeKeysFromJs();
for (const k of BRIDGE_RUNTIME_KEYS) {
  ok(rtKeys.has(k), `runtime_js.mbt uses bridge.${k}`);
}

console.log("== mock Wasm module ==");
const PAGE = 64 * 1024;
const memory = new Uint8Array(PAGE);
let bump = 32;
const store = new Map();
store.set("version", (58 << 16) | (29 << 8) | 100);
store.set("config", "mock-wasm --enable-avutil");

function malloc(n) {
  n = n | 0;
  if (n <= 0) return 0;
  const p = bump;
  bump = (bump + n + 7) & ~7;
  if (bump >= memory.length) return 0;
  return p;
}
function cstrAt(ptr) {
  if (!ptr) return "";
  let end = ptr;
  while (end < memory.length && memory[end] !== 0) end++;
  return Buffer.from(memory.subarray(ptr, end)).toString("utf8");
}
function writeCstr(s) {
  const bytes = Buffer.from(String(s), "utf8");
  const p = malloc(bytes.length + 1);
  if (!p) return 0;
  memory.set(bytes, p);
  memory[p + bytes.length] = 0;
  return p;
}

const calls = [];
function stub(name, impl) {
  return (...args) => {
    calls.push([name, ...args]);
    return impl(...args);
  };
}

const mockExports = {};
for (const name of WASM_C_EXPORTS) {
  mockExports[`_${name}`] = stub(name, () => 0);
}

mockExports._mbt_wasm_malloc = stub("mbt_wasm_malloc", malloc);
mockExports._mbt_wasm_free = stub("mbt_wasm_free", (p) => {
  void p;
});
mockExports._mbt_wasm_error_message = stub(
  "mbt_wasm_error_message",
  (code, ptr, cap) => {
    const msg = `Error number ${code} occurred`;
    const bytes = Buffer.from(msg, "utf8");
    const n = Math.min(bytes.length, (cap | 0) - 1);
    if (ptr && cap > 0) {
      memory.set(bytes.subarray(0, n), ptr);
      memory[ptr + n] = 0;
    }
    return 0;
  },
);
mockExports._mbt_wasm_strerror = stub("mbt_wasm_strerror", (code) =>
  writeCstr(`mock strerror ${code | 0}`),
);
mockExports._mbt_wasm_avutil_version = stub(
  "mbt_wasm_avutil_version",
  () => store.get("version"),
);
mockExports._mbt_wasm_avutil_configuration = stub(
  "mbt_wasm_avutil_configuration",
  () => writeCstr(store.get("config")),
);
mockExports._mbt_wasm_avcodec_find_decoder = stub(
  "mbt_wasm_avcodec_find_decoder",
  (id) => ((id | 0) === 65536 ? 1 : 0),
);
mockExports._mbt_wasm_avcodec_find_decoder_by_name = stub(
  "mbt_wasm_avcodec_find_decoder_by_name",
  (ptr, len) => {
    const s = Buffer.from(memory.subarray(ptr, ptr + len)).toString("utf8");
    return s === "pcm_s16le" ? 65536 : 0;
  },
);
mockExports._mbt_wasm_probe_buffer = stub(
  "mbt_wasm_probe_buffer",
  (ptr, len) => (len > 0 && ptr ? 2 : -22),
);
mockExports._mbt_wasm_sws_is_supported_input = stub(
  "mbt_wasm_sws_is_supported_input",
  (fmt) => ((fmt | 0) >= 0 ? 1 : 0),
);
mockExports._mbt_wasm_sws_is_supported_output = stub(
  "mbt_wasm_sws_is_supported_output",
  (fmt) => ((fmt | 0) >= 0 ? 1 : 0),
);
mockExports._mbt_wasm_sws_is_supported_endianness_conversion = stub(
  "mbt_wasm_sws_is_supported_endianness_conversion",
  () => 0,
);
mockExports._mbt_wasm_swresample_version = stub(
  "mbt_wasm_swresample_version",
  () => (4 << 16) | (12 << 8) | 100,
);
mockExports._mbt_wasm_swresample_configuration = stub(
  "mbt_wasm_swresample_configuration",
  () => writeCstr("mock-swr"),
);
mockExports._mbt_wasm_avfilter_version = stub(
  "mbt_wasm_avfilter_version",
  () => (9 << 16) | (12 << 8) | 100,
);
mockExports._mbt_wasm_avfilter_configuration = stub(
  "mbt_wasm_avfilter_configuration",
  () => writeCstr("mock-avfilter --enable-avfilter"),
);
mockExports._mbt_wasm_avfilter_license = stub(
  "mbt_wasm_avfilter_license",
  () => writeCstr("LGPL version 2.1 or later"),
);
mockExports._mbt_wasm_avfilter_find_by_name = stub(
  "mbt_wasm_avfilter_find_by_name",
  (ptr, len) => {
    const s = Buffer.from(memory.subarray(ptr, ptr + len)).toString("utf8");
    return s === "scale" || s === "hflip" || s === "buffer" ||
      s === "buffersink"
      ? 1
      : 0;
  },
);
mockExports._mbt_wasm_avfilter_graph_new = stub(
  "mbt_wasm_avfilter_graph_new",
  () => 11,
);
mockExports._mbt_wasm_avfilter_graph_dump = stub(
  "mbt_wasm_avfilter_graph_dump",
  () => writeCstr("mock-graph"),
);
const avdeviceCatalog = {
  0: [{ name: "pulse", long_name: "Pulse audio input", flags: 1 }],
  1: [{ name: "x11grab", long_name: "X11 screen capture", flags: 1 }],
  2: [{ name: "pulse", long_name: "Pulse audio output", flags: 1 }],
  3: [{ name: "xv", long_name: "XV (XVideo) output device", flags: 1 }],
};
mockExports._mbt_wasm_avdevice_version = stub(
  "mbt_wasm_avdevice_version",
  () => (60 << 16) | (3 << 8) | 100,
);
mockExports._mbt_wasm_avdevice_configuration = stub(
  "mbt_wasm_avdevice_configuration",
  () => writeCstr("mock-avdevice --enable-avdevice"),
);
mockExports._mbt_wasm_avdevice_license = stub(
  "mbt_wasm_avdevice_license",
  () => writeCstr("LGPL version 2.1 or later"),
);
mockExports._mbt_wasm_avdevice_register_all = stub(
  "mbt_wasm_avdevice_register_all",
  () => 0,
);
mockExports._mbt_wasm_avdevice_count = stub(
  "mbt_wasm_avdevice_count",
  (kind) => (avdeviceCatalog[kind | 0] || []).length,
);
mockExports._mbt_wasm_avdevice_flags = stub(
  "mbt_wasm_avdevice_flags",
  (kind, index) => {
    const d = (avdeviceCatalog[kind | 0] || [])[index | 0];
    return d ? d.flags : 0;
  },
);
mockExports._mbt_wasm_avdevice_name = stub(
  "mbt_wasm_avdevice_name",
  (kind, index) => {
    const d = (avdeviceCatalog[kind | 0] || [])[index | 0];
    return writeCstr(d ? d.name : "");
  },
);
mockExports._mbt_wasm_avdevice_long_name = stub(
  "mbt_wasm_avdevice_long_name",
  (kind, index) => {
    const d = (avdeviceCatalog[kind | 0] || [])[index | 0];
    return writeCstr(d ? d.long_name : "");
  },
);
mockExports._mbt_wasm_open_input_bytes = stub(
  "mbt_wasm_open_input_bytes",
  (_p, len) => (len > 0 ? 7 : -22),
);
mockExports._mbt_wasm_finalize_output = stub(
  "mbt_wasm_finalize_output",
  () => {
    const payload = Buffer.from("RIFF");
    const p = malloc(payload.length);
    memory.set(payload, p);
    store.set("blob_ptr", p);
    store.set("blob_len", payload.length);
    return payload.length;
  },
);
mockExports._mbt_wasm_last_blob_ptr = stub(
  "mbt_wasm_last_blob_ptr",
  () => store.get("blob_ptr") || 0,
);
mockExports._mbt_wasm_last_blob_len = stub(
  "mbt_wasm_last_blob_len",
  () => store.get("blob_len") || 0,
);
mockExports._mbt_wasm_last_blob_free = stub("mbt_wasm_last_blob_free", () => {
  store.delete("blob_ptr");
  store.delete("blob_len");
  return 0;
});
mockExports._mbt_wasm_handles_reset = stub("mbt_wasm_handles_reset", () => 0);

const mockModule = {
  HEAPU8: memory,
  UTF8ToString: (ptr) => cstrAt(ptr),
  ...mockExports,
};

const bridge = createMbtFfmpegWasmBridge(mockModule);
ok(globalThis.__mbt_ffmpeg_wasm === bridge, "installs globalThis.__mbt_ffmpeg_wasm");
ok(bridge.ready === true, "ready === true");
for (const k of BRIDGE_RUNTIME_KEYS) {
  ok(typeof bridge[k] === "function" || k === "ready", `bridge.${k} present`);
}
ok(bridge.ready === true, "ready is boolean true");
ok(typeof bridge.allocBytes === "function", "allocBytes");
ok(typeof bridge.readBytes === "function", "readBytes");
ok(typeof bridge.free === "function", "free");
ok(typeof bridge.errorMessage === "function", "errorMessage");
ok(typeof bridge.call === "function", "call");
ok(typeof bridge.callString === "function", "callString");

const payload = new Uint8Array([1, 2, 3, 4, 5]);
const p = bridge.allocBytes(payload);
ok(p !== 0, "allocBytes returns non-zero");
const round = bridge.readBytes(p, payload.length);
ok(
  round.length === 5 && round[0] === 1 && round[4] === 5,
  "readBytes round-trips Uint8Array",
);
bridge.free(p);

ok(
  bridge.call("mbt_wasm_avutil_version") === store.get("version"),
  "call(mbt_wasm_avutil_version)",
);
ok(
  bridge.callString("mbt_wasm_avutil_configuration") === store.get("config"),
  "callString(mbt_wasm_avutil_configuration)",
);
ok(
  bridge.errorMessage(-22).includes("mock strerror") ||
    bridge.errorMessage(-22).includes("Error number"),
  `errorMessage: ${bridge.errorMessage(-22)}`,
);
ok(bridge.call("mbt_wasm_avcodec_find_decoder", 65536) === 1, "find_decoder pcm");
ok(bridge.call("mbt_wasm_avcodec_find_decoder", 1) === 0, "find_decoder miss");

const name = Buffer.from("pcm_s16le");
const np = bridge.allocBytes(name);
ok(bridge.call("mbt_wasm_avcodec_find_decoder_by_name", np, name.length) === 65536,
  "find_decoder_by_name");
bridge.free(np);

ok(bridge.call("mbt_wasm_probe_buffer", 8, 16) === 2, "probe_buffer");
ok(bridge.call("mbt_wasm_sws_is_supported_input", 0) === 1, "sws_is_supported_input");
ok(
  bridge.call("mbt_wasm_sws_is_supported_endianness_conversion", 0) === 0,
  "sws endianness",
);
ok(
  bridge.call("mbt_wasm_avfilter_version") === ((9 << 16) | (12 << 8) | 100),
  "avfilter_version",
);
ok(
  bridge.callString("mbt_wasm_avfilter_configuration").includes("avfilter"),
  "avfilter_configuration",
);
const fname = Buffer.from("hflip");
const fp = bridge.allocBytes(fname);
ok(bridge.call("mbt_wasm_avfilter_find_by_name", fp, fname.length) === 1, "find hflip");
bridge.free(fp);
const miss = Buffer.from("not_a_filter");
const mp = bridge.allocBytes(miss);
ok(bridge.call("mbt_wasm_avfilter_find_by_name", mp, miss.length) === 0, "find miss");
bridge.free(mp);
ok(bridge.avfilterGraphNew() === 11, "avfilterGraphNew");
ok(bridge.avfilterFindByName("scale") === 1, "avfilterFindByName scale");
ok(bridge.avfilterVersion() === ((9 << 16) | (12 << 8) | 100), "avfilterVersion helper");
ok(
  bridge.call("mbt_wasm_avdevice_version") === ((60 << 16) | (3 << 8) | 100),
  "avdevice_version",
);
ok(
  bridge.callString("mbt_wasm_avdevice_configuration").includes("avdevice"),
  "avdevice_configuration",
);
ok(bridge.call("mbt_wasm_avdevice_register_all") === 0, "avdevice_register_all");
ok(bridge.call("mbt_wasm_avdevice_count", 0) === 1, "avdevice_count input audio");
ok(bridge.callString("mbt_wasm_avdevice_name", 0, 0) === "pulse", "avdevice_name pulse");
ok(
  bridge.callString("mbt_wasm_avdevice_long_name", 3, 0).includes("XVideo"),
  "avdevice_long_name xv",
);
ok(bridge.avdeviceVersion() === ((60 << 16) | (3 << 8) | 100), "avdeviceVersion helper");
ok(bridge.avdeviceCount(1) === 1, "avdeviceCount input video");
ok(bridge.avdeviceName(1, 0) === "x11grab", "avdeviceName x11grab");
ok(bridge.avdeviceFlags(0, 0) === 1, "avdeviceFlags pulse");

const hin = bridge.openInputBytes(new Uint8Array([0x52, 0x49, 0x46, 0x46]), "wav");
ok(hin === 7, `openInputBytes handle ${hin}`);
ok(bridge.closeInput(hin) === 0, "closeInput");

const blob = bridge.finalizeOutput(3);
ok(blob instanceof Uint8Array && blob.length === 4, "finalizeOutput returns bytes");
ok(Buffer.from(blob).toString("utf8") === "RIFF", "finalizeOutput payload");

let threw = false;
try {
  bridge.call("mbt_wasm_does_not_exist");
} catch (e) {
  threw = String(e.message).includes("not found");
}
ok(threw, "call() throws on missing export");

resetFfmpegWasm();
ok(globalThis.__mbt_ffmpeg_wasm === undefined, "resetFfmpegWasm deletes the global");

console.log("== emcc (optional) ==");
const emcc = spawnSync("emcc", ["-version"], { encoding: "utf8" });
if (emcc.status === 0) {
  const out = path.join(REPO, "scratchpad", "mbt_ffmpeg_wasm_syntax.o");
  fs.mkdirSync(path.dirname(out), { recursive: true });
  const r = spawnSync(
    "emcc",
    [
      "-c",
      "-Wall",
      "-Wextra",
      path.join(REPO, "wasm/mbt_ffmpeg_wasm.c"),
      "-o",
      out,
    ],
    { encoding: "utf8" },
  );
  ok(r.status === 0, `emcc -c wasm/mbt_ffmpeg_wasm.c\n${r.stderr || r.stdout}`);
} else {
  console.log("  skip emcc not installed");
}

if (failed) {
  console.error(`\n${failed} check(s) failed`);
  process.exit(1);
}
console.log("\nall bridge checks passed");
