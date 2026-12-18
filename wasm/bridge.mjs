/**
 * wasm/bridge.mjs — JS/Wasm bridge loader for opraying/ffmpeg (--target js).
 *
 * Usage (Browser / Web Worker / Node):
 *   import createFfmpegModule from "../vendor/wasm/mbt_ffmpeg.mjs";
 *   import { initFfmpegWasm } from "./bridge.mjs";
 *   await initFfmpegWasm(createFfmpegModule);
 *
 *   // Already-instantiated Emscripten module / mock:
 *   import { createMbtFfmpegWasmBridge } from "./bridge.mjs";
 *   createMbtFfmpegWasmBridge(wasmModule);
 *
 * Installs globalThis.__mbt_ffmpeg_wasm consumed by FfmpegRuntime/runtime_js.mbt
 * and each package's *_js.mbt backend.
 */

/** C-ABI export names from wasm/mbt_ffmpeg_wasm.c (keep in sync; test-bridge.mjs enforces). */
export const WASM_C_EXPORTS = Object.freeze([
  "mbt_wasm_malloc",
  "mbt_wasm_free",
  "mbt_wasm_error_message",
  "mbt_wasm_strerror",
  "mbt_wasm_last_handle",
  "mbt_wasm_last_i64_lo",
  "mbt_wasm_last_i64_hi",
  "mbt_wasm_last_blob_ptr",
  "mbt_wasm_last_blob_len",
  "mbt_wasm_last_blob_free",
  "mbt_wasm_error_eof",
  "mbt_wasm_error_eagain",
  "mbt_wasm_error_einval",
  "mbt_wasm_error_enomem",
  "mbt_wasm_error_enoent",
  "mbt_wasm_error_enosys",
  "mbt_wasm_avutil_version",
  "mbt_wasm_avutil_configuration",
  "mbt_wasm_avutil_license",
  "mbt_wasm_pix_fmt_name",
  "mbt_wasm_pix_fmt_from_name",
  "mbt_wasm_pix_fmt_nb_planes",
  "mbt_wasm_sample_fmt_name",
  "mbt_wasm_sample_fmt_from_name",
  "mbt_wasm_bytes_per_sample",
  "mbt_wasm_frame_new",
  "mbt_wasm_frame_close",
  "mbt_wasm_frame_unref",
  "mbt_wasm_frame_get_buffer",
  "mbt_wasm_frame_make_writable",
  "mbt_wasm_frame_is_writable",
  "mbt_wasm_frame_width",
  "mbt_wasm_frame_height",
  "mbt_wasm_frame_format",
  "mbt_wasm_frame_nb_samples",
  "mbt_wasm_frame_sample_rate",
  "mbt_wasm_frame_channels",
  "mbt_wasm_frame_set_width",
  "mbt_wasm_frame_set_height",
  "mbt_wasm_frame_set_format",
  "mbt_wasm_frame_set_nb_samples",
  "mbt_wasm_frame_set_sample_rate",
  "mbt_wasm_frame_set_channels",
  "mbt_wasm_frame_has_plane",
  "mbt_wasm_frame_plane_linesize",
  "mbt_wasm_frame_plane_size",
  "mbt_wasm_frame_copy_plane_from",
  "mbt_wasm_frame_copy_plane_to",
  "mbt_wasm_packet_new",
  "mbt_wasm_packet_close",
  "mbt_wasm_packet_unref",
  "mbt_wasm_packet_size",
  "mbt_wasm_packet_stream_index",
  "mbt_wasm_packet_flags",
  "mbt_wasm_packet_pts",
  "mbt_wasm_packet_dts",
  "mbt_wasm_packet_set_stream_index",
  "mbt_wasm_packet_set_flags",
  "mbt_wasm_packet_set_pts",
  "mbt_wasm_packet_set_dts",
  "mbt_wasm_packet_set_data",
  "mbt_wasm_packet_copy_data",
  "mbt_wasm_avcodec_version",
  "mbt_wasm_avcodec_license",
  "mbt_wasm_avcodec_find_decoder",
  "mbt_wasm_avcodec_find_decoder_by_name",
  "mbt_wasm_avcodec_find_encoder",
  "mbt_wasm_avcodec_find_encoder_by_name",
  "mbt_wasm_avcodec_name",
  "mbt_wasm_avcodec_alloc_context",
  "mbt_wasm_avcodec_open",
  "mbt_wasm_avcodec_close",
  "mbt_wasm_avcodec_is_open",
  "mbt_wasm_avcodec_flush_buffers",
  "mbt_wasm_avcodec_set_width",
  "mbt_wasm_avcodec_set_height",
  "mbt_wasm_avcodec_set_pix_fmt",
  "mbt_wasm_avcodec_set_sample_fmt",
  "mbt_wasm_avcodec_set_sample_rate",
  "mbt_wasm_avcodec_set_channels",
  "mbt_wasm_avcodec_set_channel_layout",
  "mbt_wasm_avcodec_set_bit_rate",
  "mbt_wasm_avcodec_set_gop_size",
  "mbt_wasm_avcodec_set_max_b_frames",
  "mbt_wasm_avcodec_set_time_base",
  "mbt_wasm_avcodec_send_packet",
  "mbt_wasm_avcodec_receive_frame",
  "mbt_wasm_avcodec_send_frame",
  "mbt_wasm_avcodec_receive_packet",
  "mbt_wasm_avformat_version",
  "mbt_wasm_avformat_license",
  "mbt_wasm_probe_buffer",
  "mbt_wasm_open_input_bytes",
  "mbt_wasm_close_input",
  "mbt_wasm_fmt_stream_count",
  "mbt_wasm_fmt_format_name",
  "mbt_wasm_fmt_stream_codec_name",
  "mbt_wasm_fmt_stream_codec_id",
  "mbt_wasm_fmt_stream_width",
  "mbt_wasm_fmt_stream_height",
  "mbt_wasm_fmt_stream_media_type",
  "mbt_wasm_fmt_stream_duration",
  "mbt_wasm_fmt_duration",
  "mbt_wasm_fmt_stream_time_base_num",
  "mbt_wasm_fmt_stream_time_base_den",
  "mbt_wasm_fmt_stream_nb_frames",
  "mbt_wasm_fmt_stream_avg_frame_rate_num",
  "mbt_wasm_fmt_stream_avg_frame_rate_den",
  "mbt_wasm_fmt_stream_metadata_count",
  "mbt_wasm_fmt_stream_metadata_key",
  "mbt_wasm_fmt_stream_metadata_value",
  "mbt_wasm_fmt_stream_metadata_get",
  "mbt_wasm_fmt_metadata_count",
  "mbt_wasm_fmt_metadata_key",
  "mbt_wasm_fmt_metadata_value",
  "mbt_wasm_fmt_metadata_get",
  "mbt_wasm_fmt_output_set_metadata",
  "mbt_wasm_fmt_output_set_stream_metadata",
  "mbt_wasm_fmt_find_best_stream",
  "mbt_wasm_seek_frame",
  "mbt_wasm_read_packet",
  "mbt_wasm_open_output_bytes",
  "mbt_wasm_close_output",
  "mbt_wasm_fmt_output_stream_count",
  "mbt_wasm_fmt_output_format_name",
  "mbt_wasm_add_stream",
  "mbt_wasm_copy_parameters",
  "mbt_wasm_set_stream_time_base",
  "mbt_wasm_set_stream_audio",
  "mbt_wasm_set_stream_video",
  "mbt_wasm_set_stream_extradata",
  "mbt_wasm_copy_codec_parameters",
  "mbt_wasm_fmt_output_stream_width",
  "mbt_wasm_fmt_output_stream_height",
  "mbt_wasm_fmt_output_stream_time_base_num",
  "mbt_wasm_fmt_output_stream_time_base_den",
  "mbt_wasm_open_input_path",
  "mbt_wasm_open_output_path",
  "mbt_wasm_set_timeout_ms",
  "mbt_wasm_write_header",
  "mbt_wasm_write_packet",
  "mbt_wasm_interleaved_write_frame",
  "mbt_wasm_write_trailer",
  "mbt_wasm_finalize_output",
  "mbt_wasm_swscale_version",
  "mbt_wasm_swscale_license",
  "mbt_wasm_sws_is_supported_input",
  "mbt_wasm_sws_is_supported_output",
  "mbt_wasm_sws_is_supported_endianness_conversion",
  "mbt_wasm_sws_get_context",
  "mbt_wasm_sws_scale",
  "mbt_wasm_sws_scale_slice",
  "mbt_wasm_sws_free",
  "mbt_wasm_swresample_version",
  "mbt_wasm_swresample_configuration",
  "mbt_wasm_swresample_license",
  "mbt_wasm_swresample_open",
  "mbt_wasm_swresample_convert",
  "mbt_wasm_swresample_flush",
  "mbt_wasm_swresample_get_delay",
  "mbt_wasm_swresample_get_out_samples",
  "mbt_wasm_swresample_prepare_audio_frame",
  "mbt_wasm_swresample_free",
  "mbt_wasm_avfilter_version",
  "mbt_wasm_avfilter_configuration",
  "mbt_wasm_avfilter_license",
  "mbt_wasm_avfilter_find_by_name",
  "mbt_wasm_avfilter_graph_new",
  "mbt_wasm_avfilter_graph_close",
  "mbt_wasm_avfilter_graph_create_filter",
  "mbt_wasm_avfilter_graph_create_abuffer",
  "mbt_wasm_avfilter_graph_has_filter",
  "mbt_wasm_avfilter_graph_parse_ptr",
  "mbt_wasm_avfilter_graph_parse_ptr_complete",
  "mbt_wasm_avfilter_graph_parse2",
  "mbt_wasm_avfilter_graph_config",
  "mbt_wasm_avfilter_graph_dump",
  "mbt_wasm_avfilter_graph_nb_filters",
  "mbt_wasm_avfilter_link",
  "mbt_wasm_avfilter_buffersrc_add_frame",
  "mbt_wasm_avfilter_buffersrc_close",
  "mbt_wasm_avfilter_buffersink_get_frame",
  "mbt_wasm_avfilter_buffersink_set_frame_size",
  "mbt_wasm_avfilter_buffersink_time_base",
  "mbt_wasm_avfilter_buffersink_w",
  "mbt_wasm_avfilter_buffersink_h",
  "mbt_wasm_avfilter_buffersink_format",
  "mbt_wasm_avfilter_buffersink_sample_rate",
  "mbt_wasm_avfilter_buffersink_channels",
  "mbt_wasm_avfilter_prepare_audio_frame",
  "mbt_wasm_avdevice_version",
  "mbt_wasm_avdevice_configuration",
  "mbt_wasm_avdevice_license",
  "mbt_wasm_avdevice_register_all",
  "mbt_wasm_avdevice_count",
  "mbt_wasm_avdevice_flags",
  "mbt_wasm_avdevice_name",
  "mbt_wasm_avdevice_long_name",
  "mbt_wasm_bsf_exists",
  "mbt_wasm_bsf_new",
  "mbt_wasm_bsf_set_par_in",
  "mbt_wasm_bsf_init",
  "mbt_wasm_bsf_send_packet",
  "mbt_wasm_bsf_receive_packet",
  "mbt_wasm_bsf_flush",
  "mbt_wasm_bsf_close",
  "mbt_wasm_hwdevice_find_type_by_name",
  "mbt_wasm_hwdevice_get_type_name",
  "mbt_wasm_hwdevice_iterate_types",
  "mbt_wasm_hwdevice_create",
  "mbt_wasm_hwdevice_close",
  "mbt_wasm_handles_reset",
  "mbt_wasm_handles_live",
  "mbt_wasm_hwframes_create",
  "mbt_wasm_hwframes_get_buffer",
  "mbt_wasm_hwframes_format",
  "mbt_wasm_hwframes_sw_format",
  "mbt_wasm_hwframes_width",
  "mbt_wasm_hwframes_height",
  "mbt_wasm_hwframes_close",
  "mbt_wasm_frame_hw_transfer_data",
  "mbt_wasm_frame_is_hw_frame",
  "mbt_wasm_avcodec_set_thread_count",
  "mbt_wasm_avcodec_thread_count",
  "mbt_wasm_avcodec_set_thread_type",
  "mbt_wasm_avcodec_thread_type",
  "mbt_wasm_avcodec_set_hw_device_ctx",
  "mbt_wasm_avcodec_set_hw_frames_ctx",
  "mbt_wasm_avcodec_hw_frames_ctx",
  "mbt_wasm_frame_side_data_count",
  "mbt_wasm_frame_side_data_type_at",
  "mbt_wasm_frame_side_data_get",
  "mbt_wasm_frame_add_side_data",
  "mbt_wasm_packet_side_data_count",
  "mbt_wasm_packet_side_data_type_at",
  "mbt_wasm_packet_side_data_get",
  "mbt_wasm_packet_add_side_data",
  "mbt_wasm_fmt_chapter_count",
  "mbt_wasm_fmt_chapter_id",
  "mbt_wasm_fmt_chapter_tb_num",
  "mbt_wasm_fmt_chapter_tb_den",
  "mbt_wasm_fmt_chapter_start",
  "mbt_wasm_fmt_chapter_end",
  "mbt_wasm_fmt_chapter_metadata_count",
  "mbt_wasm_fmt_chapter_metadata_key",
  "mbt_wasm_fmt_chapter_metadata_value",
  "mbt_wasm_fmt_output_add_chapter",
  "mbt_wasm_avcodec_decode_subtitle",
  "mbt_wasm_avcodec_encode_subtitle",
  "mbt_wasm_open_input_custom_io",
  "mbt_wasm_open_output_custom_io",
]);

/** Keys FfmpegRuntime/runtime_js.mbt reads on globalThis.__mbt_ffmpeg_wasm. */
export const BRIDGE_RUNTIME_KEYS = Object.freeze([
  "ready",
  "allocBytes",
  "readBytes",
  "readBytesInto",
  "scratchAlloc",
  "scratchWrite",
  "free",
  "errorMessage",
  "errorCode",
  "call",
  "call0",
  "call1",
  "call2",
  "call3",
  "call4",
  "call5",
  "callString",
]);

const STRING_EXPORTS = new Set([
  "mbt_wasm_strerror",
  "mbt_wasm_avutil_configuration",
  "mbt_wasm_avutil_license",
  "mbt_wasm_pix_fmt_name",
  "mbt_wasm_sample_fmt_name",
  "mbt_wasm_avcodec_license",
  "mbt_wasm_avcodec_name",
  "mbt_wasm_avformat_license",
  "mbt_wasm_fmt_format_name",
  "mbt_wasm_fmt_stream_codec_name",
  "mbt_wasm_fmt_stream_metadata_key",
  "mbt_wasm_fmt_stream_metadata_value",
  "mbt_wasm_fmt_stream_metadata_get",
  "mbt_wasm_fmt_metadata_key",
  "mbt_wasm_fmt_metadata_value",
  "mbt_wasm_fmt_metadata_get",
  "mbt_wasm_fmt_output_format_name",
  "mbt_wasm_swscale_license",
  "mbt_wasm_swresample_configuration",
  "mbt_wasm_swresample_license",
  "mbt_wasm_avfilter_configuration",
  "mbt_wasm_avfilter_license",
  "mbt_wasm_avfilter_graph_dump",
  "mbt_wasm_avdevice_configuration",
  "mbt_wasm_avdevice_license",
  "mbt_wasm_avdevice_name",
  "mbt_wasm_avdevice_long_name",
  "mbt_wasm_hwdevice_get_type_name",
]);

const utf8 = new TextEncoder();
const utf8dec = new TextDecoder();

function splitI64(n) {
  const v = BigInt(n);
  return [Number(v & 0xffffffffn) | 0, Number((v >> 32n) & 0xffffffffn) | 0];
}

function joinI64(lo, hi) {
  return BigInt.asIntN(
    64,
    (BigInt(hi | 0) << 32n) | BigInt(lo >>> 0),
  );
}

function getHeapU8(mod) {
  if (mod.HEAPU8) return mod.HEAPU8;
  if (mod.HEAP8) return new Uint8Array(mod.HEAP8.buffer);
  const mem = mod.memory || (mod.exports && mod.exports.memory);
  if (mem && mem.buffer) return new Uint8Array(mem.buffer);
  return null;
}

function resolveExport(mod, name) {
  const underscored = `_${name}`;
  if (typeof mod[underscored] === "function") return mod[underscored];
  if (typeof mod[name] === "function") return mod[name];
  const ex = mod.exports;
  if (ex) {
    if (typeof ex[underscored] === "function") return ex[underscored];
    if (typeof ex[name] === "function") return ex[name];
  }
  return null;
}

function utf8ToString(mod, ptr) {
  if (!ptr) return "";
  if (typeof mod.UTF8ToString === "function") return mod.UTF8ToString(ptr);
  const heap = getHeapU8(mod);
  if (!heap) return "";
  let end = ptr | 0;
  while (end < heap.length && heap[end] !== 0) end++;
  return utf8dec.decode(heap.subarray(ptr | 0, end));
}

/**
 * Wrap an instantiated Emscripten module (or a mock with the same export
 * shape) and install globalThis.__mbt_ffmpeg_wasm.
 *
 * @param {object} wasmModule
 * @returns {import("./bridge.d.ts").MbtFfmpegWasmBridge}
 */
export function createMbtFfmpegWasmBridge(wasmModule) {
  if (!wasmModule || typeof wasmModule !== "object") {
    throw new Error("createMbtFfmpegWasmBridge: wasmModule is required");
  }
  const mod = wasmModule;
  const nextGeneration = () => {
    const seq = ((globalThis.__mbt_gen_seq | 0) + 1) | 0;
    globalThis.__mbt_gen_seq = seq === 0 ? 1 : seq;
    return globalThis.__mbt_gen_seq;
  };
  let generation = nextGeneration();
  const exportCache = Object.create(null);
  const errCache = Object.create(null);

  const getExport = (name) => {
    const cached = exportCache[name];
    if (cached !== undefined) return cached;
    const fn = resolveExport(mod, name);
    exportCache[name] = fn;
    return fn;
  };

  const requireExport = (name) => {
    const fn = getExport(name);
    if (typeof fn !== "function") {
      throw new Error(`mbt_ffmpeg_wasm export not found: _${name}`);
    }
    return fn;
  };

  const mallocFn =
    getExport("mbt_wasm_malloc") ||
    getExport("malloc") ||
    (typeof mod._malloc === "function" ? mod._malloc : null);

  const freeFn =
    getExport("mbt_wasm_free") ||
    getExport("free") ||
    (typeof mod._free === "function" ? mod._free : null);

  const malloc = (n) => {
    if (typeof mallocFn !== "function" || n <= 0) return 0;
    return mallocFn(n | 0) | 0;
  };

  const nativeFree = (ptr) => {
    if (typeof freeFn === "function" && ptr) freeFn(ptr | 0);
  };

  let scratchPtr = 0;
  let scratchCap = 0;

  const resetScratch = () => {
    if (scratchPtr) {
      nativeFree(scratchPtr);
      scratchPtr = 0;
      scratchCap = 0;
    }
  };

  const scratchAlloc = (n) => {
    const need = n | 0;
    if (need <= 0) return 0;
    if (need <= scratchCap && scratchPtr !== 0) return scratchPtr;
    if (scratchPtr !== 0) {
      nativeFree(scratchPtr);
      scratchPtr = 0;
      scratchCap = 0;
    }
    const nextCap = need > 4096 ? need : 4096;
    const ptr = malloc(nextCap) | 0;
    if (ptr === 0) return 0;
    scratchPtr = ptr;
    scratchCap = nextCap;
    return ptr;
  };

  const scratchWrite = (bytes) => {
    const u8 = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
    if (u8.length === 0) return 0;
    const ptr = scratchAlloc(u8.length);
    if (ptr === 0) return 0;
    const heap = getHeapU8(mod);
    if (!heap) return 0;
    heap.set(u8, ptr);
    return ptr;
  };

  const allocBytes = (bytes) => {
    const u8 = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
    if (u8.length === 0) return 0;
    const ptr = malloc(u8.length) | 0;
    if (ptr === 0) return 0;
    const heap = getHeapU8(mod);
    if (!heap) {
      nativeFree(ptr);
      return 0;
    }
    heap.set(u8, ptr);
    return ptr;
  };

  const readBytes = (ptr, len) => {
    if (!ptr || len <= 0) return new Uint8Array(0);
    const heap = getHeapU8(mod);
    if (!heap) return new Uint8Array(0);
    return heap.slice(ptr, ptr + len);
  };

  const readBytesInto = (ptr, len, dst) => {
    if (!ptr || len <= 0 || !dst) return;
    const heap = getHeapU8(mod);
    if (!heap) return;
    dst.set(heap.subarray(ptr, ptr + len), 0);
  };

  const free = (ptr) => {
    if (ptr) nativeFree(ptr | 0);
  };

  const errorMessage = (code) => {
    const strFn = getExport("mbt_wasm_strerror");
    if (typeof strFn === "function") {
      const p = strFn(code | 0) | 0;
      if (p) return utf8ToString(mod, p);
    }
    const cap = 256;
    const ptr = malloc(cap) | 0;
    if (!ptr) return `Error number ${code} occurred`;
    try {
      const fn = getExport("mbt_wasm_error_message");
      if (typeof fn === "function") fn(code | 0, ptr, cap);
      return utf8ToString(mod, ptr);
    } finally {
      nativeFree(ptr);
    }
  };

  const call0 = (name) => requireExport(name)() | 0;
  const call1 = (name, a0) => requireExport(name)(a0 | 0) | 0;
  const call2 = (name, a0, a1) => requireExport(name)(a0 | 0, a1 | 0) | 0;
  const call3 = (name, a0, a1, a2) =>
    requireExport(name)(a0 | 0, a1 | 0, a2 | 0) | 0;
  const call4 = (name, a0, a1, a2, a3) =>
    requireExport(name)(a0 | 0, a1 | 0, a2 | 0, a3 | 0) | 0;
  const call5 = (name, a0, a1, a2, a3, a4) =>
    requireExport(name)(a0 | 0, a1 | 0, a2 | 0, a3 | 0, a4 | 0) | 0;

  const call = (name, ...args) => requireExport(name)(...args) | 0;

  const callString = (name, ...args) => {
    const fn = getExport(name);
    if (typeof fn !== "function") return "";
    const ptr = fn(...args) | 0;
    return ptr ? utf8ToString(mod, ptr) : "";
  };

  const errorCode = (name, fallback) => {
    const hit = errCache[name];
    if (hit !== undefined) return hit;
    const fn = getExport(name);
    if (typeof fn === "function") {
      try {
        const v = fn() | 0;
        if (v < 0 && v !== -1347179086) {
          errCache[name] = v;
          return v;
        }
      } catch (_) {}
    }
    return fallback | 0;
  };

  const withBytes = (bytes, fn) => {
    const u8 = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
    const ptr = allocBytes(u8);
    if (u8.length > 0 && ptr === 0) return -12; /* AVERROR(ENOMEM) */
    try {
      return fn(ptr, u8.length);
    } finally {
      if (ptr) free(ptr);
    }
  };

  const withUtf8 = (s, fn) => {
    const bytes = utf8.encode(s == null ? "" : String(s));
    return withBytes(bytes, fn);
  };

  const lastHandle = () => call("mbt_wasm_last_handle");
  const lastI64 = () =>
    joinI64(call("mbt_wasm_last_i64_lo"), call("mbt_wasm_last_i64_hi"));
  const takeBlob = () => {
    const ptr = call("mbt_wasm_last_blob_ptr");
    const len = call("mbt_wasm_last_blob_len");
    const out = readBytes(ptr, len);
    call("mbt_wasm_last_blob_free");
    return out;
  };

  const bridge = {
    ready: true,
    get generation() {
      return generation;
    },
    module: mod,
    allocBytes,
    readBytes,
    readBytesInto,
    scratchAlloc,
    scratchWrite,
    free,
    errorMessage,
    errorCode,
    call,
    call0,
    call1,
    call2,
    call3,
    call4,
    call5,
    callString,
    exports: WASM_C_EXPORTS,
    stringExports: STRING_EXPORTS,

    lastHandle,
    lastI64,
    takeBlob,
    handlesReset: () => {
      resetScratch();
      generation = nextGeneration();
      return call0("mbt_wasm_handles_reset");
    },
    handlesLive: () => call0("mbt_wasm_handles_live"),

    openInputBytes: (bytes, formatHint = "") =>
      withBytes(bytes, (ptr, len) =>
        withUtf8(formatHint, (hptr, hlen) =>
          call("mbt_wasm_open_input_bytes", ptr, len, hptr, hlen),
        ),
      ),
    closeInput: (h) => call("mbt_wasm_close_input", h | 0),
    readPacket: (h) => call("mbt_wasm_read_packet", h | 0),
    seekFrame: (h, streamIndex, timestamp, flags) => {
      const [lo, hi] = splitI64(timestamp);
      return call(
        "mbt_wasm_seek_frame",
        h | 0,
        streamIndex | 0,
        lo,
        hi,
        flags | 0,
      );
    },
    openOutputBytes: (formatName) =>
      withUtf8(formatName, (ptr, len) =>
        call("mbt_wasm_open_output_bytes", ptr, len),
      ),
    addStream: (h, codecId) => call("mbt_wasm_add_stream", h | 0, codecId | 0),
    writeHeader: (h) => call("mbt_wasm_write_header", h | 0),
    writePacket: (h, pkt) => call("mbt_wasm_write_packet", h | 0, pkt | 0),
    interleavedWriteFrame: (h, pkt) =>
      call("mbt_wasm_interleaved_write_frame", h | 0, pkt | 0),
    writeTrailer: (h) => call("mbt_wasm_write_trailer", h | 0),
    finalizeOutput: (h) => {
      const rc = call("mbt_wasm_finalize_output", h | 0);
      if (rc < 0) return rc;
      return takeBlob();
    },
    closeOutput: (h) => call("mbt_wasm_close_output", h | 0),
    openInputPath: (path) =>
      withUtf8(path, (ptr, len) => call("mbt_wasm_open_input_path", ptr, len)),
    openOutputPath: (path, formatName = "") =>
      withUtf8(path, (pptr, plen) =>
        withUtf8(formatName, (fptr, flen) =>
          call("mbt_wasm_open_output_path", pptr, plen, fptr, flen),
        ),
      ),
    setTimeoutMs: (h, timeoutMs) => {
      const [lo, hi] = splitI64(timeoutMs);
      return call("mbt_wasm_set_timeout_ms", h | 0, lo, hi);
    },
    setStreamVideo: (
      h,
      index,
      codecId,
      width,
      height,
      pixFmt,
      timeBaseNum,
      timeBaseDen,
      bitRate = 0,
    ) => {
      const [lo, hi] = splitI64(bitRate);
      return call(
        "mbt_wasm_set_stream_video",
        h | 0,
        index | 0,
        codecId | 0,
        width | 0,
        height | 0,
        pixFmt | 0,
        timeBaseNum | 0,
        timeBaseDen | 0,
        lo,
        hi,
      );
    },
    bsfExists: (name) =>
      withUtf8(name, (ptr, len) => call("mbt_wasm_bsf_exists", ptr, len)),
    bsfNew: (name) =>
      withUtf8(name, (ptr, len) => call("mbt_wasm_bsf_new", ptr, len)),
    hwdeviceFindTypeByName: (name) =>
      withUtf8(name, (ptr, len) =>
        call("mbt_wasm_hwdevice_find_type_by_name", ptr, len),
      ),
    hwdeviceGetTypeName: (deviceType) =>
      callString("mbt_wasm_hwdevice_get_type_name", deviceType | 0),
    hwdeviceIterateTypes: (prev) =>
      call("mbt_wasm_hwdevice_iterate_types", prev | 0),
    hwdeviceCreate: (deviceType, device = "") =>
      withUtf8(device, (ptr, len) =>
        call("mbt_wasm_hwdevice_create", deviceType | 0, ptr, len),
      ),
    hwdeviceClose: (h) => call("mbt_wasm_hwdevice_close", h | 0),

    findDecoder: (codecId) => call("mbt_wasm_avcodec_find_decoder", codecId | 0),
    findEncoder: (codecId) => call("mbt_wasm_avcodec_find_encoder", codecId | 0),
    allocCodecContext: (codecId, encoder) =>
      call("mbt_wasm_avcodec_alloc_context", codecId | 0, encoder ? 1 : 0),
    openCodec: (h) => call("mbt_wasm_avcodec_open", h | 0),
    closeCodec: (h) => call("mbt_wasm_avcodec_close", h | 0),
    flushBuffers: (h) => call("mbt_wasm_avcodec_flush_buffers", h | 0),
    sendPacket: (ctx, pkt) =>
      call("mbt_wasm_avcodec_send_packet", ctx | 0, pkt | 0),
    receiveFrame: (ctx) => call("mbt_wasm_avcodec_receive_frame", ctx | 0),
    sendFrame: (ctx, frame) =>
      call("mbt_wasm_avcodec_send_frame", ctx | 0, frame | 0),
    receivePacket: (ctx) => call("mbt_wasm_avcodec_receive_packet", ctx | 0),

    swsIsSupportedInput: (fmt) =>
      call("mbt_wasm_sws_is_supported_input", fmt | 0),
    swsIsSupportedOutput: (fmt) =>
      call("mbt_wasm_sws_is_supported_output", fmt | 0),
    swsIsSupportedEndiannessConversion: (fmt) =>
      call("mbt_wasm_sws_is_supported_endianness_conversion", fmt | 0),
    swsGetContext: (srcW, srcH, srcFmt, dstW, dstH, dstFmt, flags) =>
      call(
        "mbt_wasm_sws_get_context",
        srcW | 0,
        srcH | 0,
        srcFmt | 0,
        dstW | 0,
        dstH | 0,
        dstFmt | 0,
        flags | 0,
      ),
    swsScale: (ctx, src, dst) =>
      call("mbt_wasm_sws_scale", ctx | 0, src | 0, dst | 0),
    swsFree: (h) => call("mbt_wasm_sws_free", h | 0),

    swrOpen: (inLayout, inFmt, inRate, outLayout, outFmt, outRate) => {
      const [ilo, ihi] = splitI64(inLayout);
      const [olo, ohi] = splitI64(outLayout);
      return call(
        "mbt_wasm_swresample_open",
        ilo,
        ihi,
        inFmt | 0,
        inRate | 0,
        olo,
        ohi,
        outFmt | 0,
        outRate | 0,
      );
    },
    swrConvert: (ctx, src) =>
      call("mbt_wasm_swresample_convert", ctx | 0, src | 0),
    swrFlush: (ctx) => call("mbt_wasm_swresample_flush", ctx | 0),
    swrGetDelay: (ctx, base) => {
      const [lo, hi] = splitI64(base);
      const rc = call("mbt_wasm_swresample_get_delay", ctx | 0, lo, hi);
      return rc < 0 ? 0n : lastI64();
    },
    swrGetOutSamples: (ctx, inSamples) =>
      call("mbt_wasm_swresample_get_out_samples", ctx | 0, inSamples | 0),
    swrFree: (h) => call("mbt_wasm_swresample_free", h | 0),

    avfilterVersion: () => call("mbt_wasm_avfilter_version") >>> 0,
    avfilterFindByName: (name) =>
      withUtf8(name, (ptr, len) =>
        call("mbt_wasm_avfilter_find_by_name", ptr, len),
      ),
    avfilterGraphNew: () => call("mbt_wasm_avfilter_graph_new"),
    avfilterGraphClose: (h) => call("mbt_wasm_avfilter_graph_close", h | 0),
    avfilterGraphCreateFilter: (h, filterName, instName, args = "") =>
      withUtf8(filterName, (fptr, flen) =>
        withUtf8(instName, (iptr, ilen) =>
          withUtf8(args, (aptr, alen) =>
            call(
              "mbt_wasm_avfilter_graph_create_filter",
              h | 0,
              fptr,
              flen,
              iptr,
              ilen,
              aptr,
              alen,
            ),
          ),
        ),
      ),
    avfilterGraphParsePtr: (h, filters, srcName, sinkName) =>
      withUtf8(filters, (fptr, flen) =>
        withUtf8(srcName, (sptr, slen) =>
          withUtf8(sinkName, (kptr, klen) =>
            call(
              "mbt_wasm_avfilter_graph_parse_ptr",
              h | 0,
              fptr,
              flen,
              sptr,
              slen,
              kptr,
              klen,
            ),
          ),
        ),
      ),
    avfilterGraphConfig: (h) => call("mbt_wasm_avfilter_graph_config", h | 0),
    avfilterGraphDump: (h) => callString("mbt_wasm_avfilter_graph_dump", h | 0),
    avfilterBuffersrcAddFrame: (h, name, frame, flags) =>
      withUtf8(name, (ptr, len) =>
        call(
          "mbt_wasm_avfilter_buffersrc_add_frame",
          h | 0,
          ptr,
          len,
          frame | 0,
          flags | 0,
        ),
      ),
    avfilterBuffersinkGetFrame: (h, name, frame) =>
      withUtf8(name, (ptr, len) =>
        call(
          "mbt_wasm_avfilter_buffersink_get_frame",
          h | 0,
          ptr,
          len,
          frame | 0,
        ),
      ),

    avdeviceVersion: () => call("mbt_wasm_avdevice_version") >>> 0,
    avdeviceConfiguration: () => callString("mbt_wasm_avdevice_configuration"),
    avdeviceLicense: () => callString("mbt_wasm_avdevice_license"),
    avdeviceRegisterAll: () => call("mbt_wasm_avdevice_register_all"),
    avdeviceCount: (kind) => call("mbt_wasm_avdevice_count", kind | 0),
    avdeviceFlags: (kind, index) =>
      call("mbt_wasm_avdevice_flags", kind | 0, index | 0),
    avdeviceName: (kind, index) =>
      callString("mbt_wasm_avdevice_name", kind | 0, index | 0),
    avdeviceLongName: (kind, index) =>
      callString("mbt_wasm_avdevice_long_name", kind | 0, index | 0),
  };

  globalThis.__mbt_ffmpeg_wasm = bridge;
  return bridge;
}

export async function initFfmpegWasm(moduleFactory, moduleOptions = {}) {
  const mod = await moduleFactory(moduleOptions);
  return createMbtFfmpegWasmBridge(mod);
}

export function resetFfmpegWasm() {
  const b = globalThis.__mbt_ffmpeg_wasm;
  if (b && b.ready && typeof b.handlesReset === "function") {
    try {
      b.handlesReset();
    } catch {
      /* mock modules may omit the export */
    }
  }
  delete globalThis.__mbt_ffmpeg_wasm;
}
