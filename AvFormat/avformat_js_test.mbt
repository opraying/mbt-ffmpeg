// port-status: accepted

///|
extern "js" fn js_install_avformat_handle_mock() -> Unit =
  #| () => {
  #|   const prev = globalThis.__mbt_ffmpeg_wasm;
  #|   const heap = new Map();
  #|   const live = new Set();
  #|   const slots = new Map();
  #|   let bump = 16;
  #|   let nextH = 1;
  #|   let lastHandle = 0;
  #|   let lastI64 = 0n;
  #|   let blobPtr = 0;
  #|   let blobLen = 0;
  #|   const EOF = -541478725;
  #|   const EINVAL = -22;
  #|   const NOPTS = -9223372036854775808n;
  #|   function allocBytes(bytes) {
  #|     const u8 = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  #|     if (u8.length === 0) return 0;
  #|     const ptr = bump;
  #|     bump += u8.length + 8;
  #|     heap.set(ptr, u8.slice());
  #|     live.add(ptr);
  #|     return ptr;
  #|   }
  #|   function readBytes(ptr, len) {
  #|     const u8 = heap.get(ptr | 0) || new Uint8Array(0);
  #|     return u8.slice(0, len | 0);
  #|   }
  #|   function free(ptr) {
  #|     ptr |= 0;
  #|     if (!ptr) return;
  #|     live.delete(ptr);
  #|     heap.delete(ptr);
  #|   }
  #|   function readStr(ptr, len) {
  #|     const u8 = heap.get(ptr | 0);
  #|     if (!u8) return "";
  #|     return new TextDecoder().decode(u8.subarray(0, len | 0));
  #|   }
  #|   function allocSlot(obj) {
  #|     const id = nextH++;
  #|     slots.set(id, obj);
  #|     return id;
  #|   }
  #|   function joinI64(lo, hi) {
  #|     return BigInt.asIntN(64, (BigInt(hi | 0) << 32n) | BigInt((lo | 0) >>> 0));
  #|   }
  #|   function inOf(s) { return s && s.kind === "fmt_in" ? s : null; }
  #|   function outOf(s) { return s && s.kind === "fmt_out" ? s : null; }
  #|   function pktOf(s) { return s && s.kind === "packet" ? s : null; }
  #|   function call(name, ...a) {
  #|     switch (name) {
  #|       case "mbt_wasm_avformat_version": return (60 << 16) | (16 << 8) | 100;
  #|       case "mbt_wasm_fmt_output_add_chapter": {
  #|         const s = outOf(slots.get(a[0] | 0));
  #|         if (!s) return EINVAL;
  #|         s.chapters = s.chapters || [];
  #|         s.chapters.push({
  #|           id: joinI64(a[1], a[2]), tbNum: a[3] | 0, tbDen: a[4] | 0,
  #|           start: joinI64(a[5], a[6]), end: joinI64(a[7], a[8]),
  #|           title: readStr(a[9], a[10]),
  #|         });
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_fmt_chapter_count": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         return s && s.chapters ? s.chapters.length : 0;
  #|       }
  #|       case "mbt_wasm_fmt_chapter_id": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         const ch = s && s.chapters && s.chapters[a[1] | 0];
  #|         lastI64 = ch ? ch.id : 0n; return 0;
  #|       }
  #|       case "mbt_wasm_fmt_chapter_tb_num": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         const ch = s && s.chapters && s.chapters[a[1] | 0];
  #|         return ch ? ch.tbNum : 0;
  #|       }
  #|       case "mbt_wasm_fmt_chapter_tb_den": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         const ch = s && s.chapters && s.chapters[a[1] | 0];
  #|         return ch ? ch.tbDen : 1;
  #|       }
  #|       case "mbt_wasm_fmt_chapter_start": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         const ch = s && s.chapters && s.chapters[a[1] | 0];
  #|         lastI64 = ch ? ch.start : 0n; return 0;
  #|       }
  #|       case "mbt_wasm_fmt_chapter_end": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         const ch = s && s.chapters && s.chapters[a[1] | 0];
  #|         lastI64 = ch ? ch.end : 0n; return 0;
  #|       }
  #|       case "mbt_wasm_fmt_chapter_metadata_count": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         const ch = s && s.chapters && s.chapters[a[1] | 0];
  #|         return ch && ch.title ? 1 : 0;
  #|       }
  #|       case "mbt_wasm_open_input_custom_io": {
  #|         const ioId = a[0] | 0;
  #|         const m = globalThis.__mbt_ffmpeg_custom_io;
  #|         const entry = m && m.get(ioId);
  #|         if (!entry || !entry.read) return EINVAL;
  #|         const chunk = entry.read(64);
  #|         if (entry.seek) entry.seek(0n, 65536);
  #|         return allocSlot({
  #|           kind: "fmt_in", streams: 1, codecId: 65536, mediaType: 1,
  #|           width: 0, height: 0, sampleRate: 44100, channels: 1,
  #|           duration: 1000000n, bitRate: 705600n, tbNum: 1, tbDen: 44100,
  #|           pktIndex: 0, packets: [chunk], chapters: [{ id: 1n, tbNum: 1, tbDen: 1000, start: 0n, end: 5000n, title: "Intro" }],
  #|         });
  #|       }
  #|       case "mbt_wasm_open_output_custom_io": {
  #|         const ioId = a[2] | 0;
  #|         const m = globalThis.__mbt_ffmpeg_custom_io;
  #|         const entry = m && m.get(ioId);
  #|         if (!entry || !entry.write) return EINVAL;
  #|         entry.write(new Uint8Array([1, 2, 3, 4]));
  #|         return allocSlot({ kind: "fmt_out", format: readStr(a[0], a[1]), streams: 0, packets: [], chapters: [] });
  #|       }
  #|       case "mbt_wasm_open_input_bytes": {
  #|         if ((a[1] | 0) <= 0) return EINVAL;
  #|         return allocSlot({
  #|           kind: "fmt_in", streams: 1, codecId: 65536, mediaType: 1,
  #|           codecName: "pcm_s16le", formatName: "wav", duration: 100000n,
  #|           tbNum: 1, tbDen: 44100, nbFrames: 4n, avgNum: 0, avgDen: 1,
  #|           meta: [["title", "tone"]], packetsLeft: 1, width: 0, height: 0,
  #|         });
  #|       }
  #|       case "mbt_wasm_close_input": slots.delete(a[0] | 0); return 0;
  #|       case "mbt_wasm_fmt_stream_count": {
  #|         const s = inOf(slots.get(a[0] | 0)); return s ? s.streams : 0;
  #|       }
  #|       case "mbt_wasm_fmt_stream_codec_id": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         if (!s || (a[1] | 0) !== 0) return -1;
  #|         return s.codecId;
  #|       }
  #|       case "mbt_wasm_fmt_stream_media_type": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         if (!s || (a[1] | 0) !== 0) return -1000;
  #|         return s.mediaType;
  #|       }
  #|       case "mbt_wasm_fmt_stream_duration": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         if (!s || (a[1] | 0) !== 0) return EINVAL;
  #|         lastI64 = s.duration; return 0;
  #|       }
  #|       case "mbt_wasm_fmt_duration": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         if (!s) return EINVAL;
  #|         lastI64 = s.duration; return 0;
  #|       }
  #|       case "mbt_wasm_fmt_stream_time_base_num": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         return s && (a[1] | 0) === 0 ? s.tbNum : 0;
  #|       }
  #|       case "mbt_wasm_fmt_stream_time_base_den": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         return s && (a[1] | 0) === 0 ? s.tbDen : 0;
  #|       }
  #|       case "mbt_wasm_fmt_stream_nb_frames": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         if (!s || (a[1] | 0) !== 0) return EINVAL;
  #|         lastI64 = s.nbFrames; return 0;
  #|       }
  #|       case "mbt_wasm_fmt_stream_avg_frame_rate_num": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         return s && (a[1] | 0) === 0 ? s.avgNum : 0;
  #|       }
  #|       case "mbt_wasm_fmt_stream_avg_frame_rate_den": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         return s && (a[1] | 0) === 0 ? s.avgDen : 1;
  #|       }
  #|       case "mbt_wasm_fmt_stream_metadata_count": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         return s && (a[1] | 0) === 0 ? s.meta.length : 0;
  #|       }
  #|       case "mbt_wasm_fmt_find_best_stream": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         if (!s) return EINVAL;
  #|         return (a[1] | 0) === 1 ? 0 : -2;
  #|       }
  #|       case "mbt_wasm_seek_frame": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         return s ? 0 : EINVAL;
  #|       }
  #|       case "mbt_wasm_read_packet": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         if (!s) return EINVAL;
  #|         lastHandle = 0;
  #|         if (s.packetsLeft <= 0) return EOF;
  #|         s.packetsLeft--;
  #|         lastHandle = allocSlot({
  #|           kind: "packet", data: new Uint8Array([0, 0, 1, 0]),
  #|           pts: 0n, dts: 0n, streamIndex: 0, flags: 1,
  #|         });
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_open_output_bytes": {
  #|         const fmt = readStr(a[0], a[1]) || "wav";
  #|         return allocSlot({
  #|           kind: "fmt_out", formatName: fmt, streams: [],
  #|           header: false, trailer: false, packets: 0,
  #|         });
  #|       }
  #|       case "mbt_wasm_close_output": slots.delete(a[0] | 0); return 0;
  #|       case "mbt_wasm_fmt_output_stream_count": {
  #|         const s = outOf(slots.get(a[0] | 0));
  #|         return s ? s.streams.length : 0;
  #|       }
  #|       case "mbt_wasm_add_stream": {
  #|         const s = outOf(slots.get(a[0] | 0));
  #|         if (!s) return EINVAL;
  #|         const idx = s.streams.length;
  #|         s.streams.push({
  #|           codecId: a[1] | 0, tbNum: 1, tbDen: 1, rate: 0, ch: 0,
  #|           width: 0, height: 0, pixFmt: -1, extra: null,
  #|         });
  #|         return idx;
  #|       }
  #|       case "mbt_wasm_copy_parameters": {
  #|         const d = outOf(slots.get(a[0] | 0));
  #|         const s = inOf(slots.get(a[2] | 0));
  #|         if (!d || !s) return EINVAL;
  #|         const st = d.streams[a[1] | 0];
  #|         if (!st || (a[3] | 0) !== 0) return EINVAL;
  #|         st.codecId = s.codecId; st.tbNum = s.tbNum; st.tbDen = s.tbDen;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_set_stream_time_base": {
  #|         const s = outOf(slots.get(a[0] | 0));
  #|         const st = s && s.streams[a[1] | 0];
  #|         if (!st || (a[3] | 0) === 0) return EINVAL;
  #|         st.tbNum = a[2] | 0; st.tbDen = a[3] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_set_stream_audio": {
  #|         const s = outOf(slots.get(a[0] | 0));
  #|         const st = s && s.streams[a[1] | 0];
  #|         if (!st || (a[2] | 0) <= 0 || (a[3] | 0) <= 0) return EINVAL;
  #|         st.rate = a[2] | 0; st.ch = a[3] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_set_stream_video": {
  #|         const s = outOf(slots.get(a[0] | 0));
  #|         const st = s && s.streams[a[1] | 0];
  #|         if (!st || (a[3] | 0) <= 0 || (a[4] | 0) <= 0 || (a[6] | 0) <= 0 || (a[7] | 0) <= 0) return EINVAL;
  #|         st.codecId = a[2] | 0; st.width = a[3] | 0; st.height = a[4] | 0;
  #|         st.pixFmt = a[5] | 0; st.tbNum = a[6] | 0; st.tbDen = a[7] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_set_stream_extradata": {
  #|         const s = outOf(slots.get(a[0] | 0));
  #|         const st = s && s.streams[a[1] | 0];
  #|         if (!st || (a[3] | 0) < 0) return EINVAL;
  #|         const src = heap.get(a[2] | 0);
  #|         st.extra = src ? src.slice(0, a[3] | 0) : new Uint8Array(a[3] | 0);
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_copy_codec_parameters": {
  #|         const s = outOf(slots.get(a[0] | 0));
  #|         const st = s && s.streams[a[1] | 0];
  #|         if (!st) return EINVAL;
  #|         if ((a[2] | 0) > 0) st.codecId = a[2] | 0;
  #|         if ((a[3] | 0) > 0) st.width = a[3] | 0;
  #|         if ((a[4] | 0) > 0) st.height = a[4] | 0;
  #|         st.pixFmt = a[5] | 0;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_fmt_stream_width":
  #|       case "mbt_wasm_fmt_output_stream_width": {
  #|         const s = inOf(slots.get(a[0] | 0)) || outOf(slots.get(a[0] | 0));
  #|         if (!s) return 0;
  #|         if (s.kind === "fmt_out") {
  #|           const st = s.streams[a[1] | 0];
  #|           return st ? (st.width | 0) : 0;
  #|         }
  #|         return (s.width | 0);
  #|       }
  #|       case "mbt_wasm_fmt_stream_height":
  #|       case "mbt_wasm_fmt_output_stream_height": {
  #|         const s = inOf(slots.get(a[0] | 0)) || outOf(slots.get(a[0] | 0));
  #|         if (!s) return 0;
  #|         if (s.kind === "fmt_out") {
  #|           const st = s.streams[a[1] | 0];
  #|           return st ? (st.height | 0) : 0;
  #|         }
  #|         return (s.height | 0);
  #|       }
  #|       case "mbt_wasm_open_input_path": {
  #|         const p = readStr(a[0], a[1]);
  #|         if (!p) return EINVAL;
  #|         return allocSlot({
  #|           kind: "fmt_in", streams: 1, codecId: 65536, mediaType: 1,
  #|           codecName: "pcm_s16le", formatName: "wav", duration: 100000n,
  #|           tbNum: 1, tbDen: 44100, nbFrames: 4n, avgNum: 0, avgDen: 1,
  #|           meta: [["title", "tone"]], packetsLeft: 1, width: 0, height: 0,
  #|         });
  #|       }
  #|       case "mbt_wasm_open_output_path": {
  #|         const p = readStr(a[0], a[1]);
  #|         if (!p) return EINVAL;
  #|         const fmt = readStr(a[2], a[3]) || "wav";
  #|         return allocSlot({
  #|           kind: "fmt_out", formatName: fmt, streams: [],
  #|           header: false, trailer: false, packets: 0, path: p,
  #|         });
  #|       }
  #|       case "mbt_wasm_set_timeout_ms": {
  #|         const s = inOf(slots.get(a[0] | 0));
  #|         if (!s) return EINVAL;
  #|         const ms = joinI64(a[1], a[2]);
  #|         if (ms < 0n) return EINVAL;
  #|         s.timeoutMs = ms;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_write_header": {
  #|         const s = outOf(slots.get(a[0] | 0));
  #|         if (!s) return EINVAL;
  #|         s.header = true; return 0;
  #|       }
  #|       case "mbt_wasm_write_packet":
  #|       case "mbt_wasm_interleaved_write_frame": {
  #|         const s = outOf(slots.get(a[0] | 0));
  #|         const p = pktOf(slots.get(a[1] | 0));
  #|         if (!s || !p || !s.header || s.trailer) return EINVAL;
  #|         s.packets++; return 0;
  #|       }
  #|       case "mbt_wasm_write_trailer": {
  #|         const s = outOf(slots.get(a[0] | 0));
  #|         if (!s || !s.header) return EINVAL;
  #|         s.trailer = true; return 0;
  #|       }
  #|       case "mbt_wasm_finalize_output": {
  #|         const s = outOf(slots.get(a[0] | 0));
  #|         if (!s) return EINVAL;
  #|         const payload = new Uint8Array([82, 73, 70, 70]);
  #|         blobPtr = allocBytes(payload);
  #|         blobLen = payload.length;
  #|         slots.delete(a[0] | 0);
  #|         return blobLen;
  #|       }
  #|       case "mbt_wasm_packet_new":
  #|         return allocSlot({ kind: "packet", data: new Uint8Array(0), pts: NOPTS, dts: NOPTS, streamIndex: 0, flags: 0 });
  #|       case "mbt_wasm_packet_close": slots.delete(a[0] | 0); return 0;
  #|       case "mbt_wasm_packet_stream_index": {
  #|         const p = pktOf(slots.get(a[0] | 0)); return p ? p.streamIndex : 0;
  #|       }
  #|       case "mbt_wasm_packet_flags": {
  #|         const p = pktOf(slots.get(a[0] | 0)); return p ? p.flags : 0;
  #|       }
  #|       case "mbt_wasm_packet_pts": {
  #|         const p = pktOf(slots.get(a[0] | 0)); lastI64 = p ? p.pts : NOPTS; return 0;
  #|       }
  #|       case "mbt_wasm_packet_dts": {
  #|         const p = pktOf(slots.get(a[0] | 0)); lastI64 = p ? p.dts : NOPTS; return 0;
  #|       }
  #|       case "mbt_wasm_packet_set_stream_index": {
  #|         const p = pktOf(slots.get(a[0] | 0)); if (!p) return EINVAL; p.streamIndex = a[1] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_packet_set_flags": {
  #|         const p = pktOf(slots.get(a[0] | 0)); if (!p) return EINVAL; p.flags = a[1] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_packet_set_pts": {
  #|         const p = pktOf(slots.get(a[0] | 0)); if (!p) return EINVAL; p.pts = joinI64(a[1], a[2]); return 0;
  #|       }
  #|       case "mbt_wasm_packet_set_dts": {
  #|         const p = pktOf(slots.get(a[0] | 0)); if (!p) return EINVAL; p.dts = joinI64(a[1], a[2]); return 0;
  #|       }
  #|       case "mbt_wasm_packet_set_data": {
  #|         const p = pktOf(slots.get(a[0] | 0));
  #|         if (!p || (a[2] | 0) < 0) return EINVAL;
  #|         const src = heap.get(a[1] | 0);
  #|         const len = a[2] | 0;
  #|         p.data = src ? src.slice(0, len) : new Uint8Array(len);
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_packet_copy_data": {
  #|         const p = pktOf(slots.get(a[0] | 0));
  #|         if (!p) return EINVAL;
  #|         if (!p.data.length) { blobPtr = 0; blobLen = 0; return 0; }
  #|         blobPtr = allocBytes(p.data);
  #|         blobLen = p.data.length;
  #|         return blobLen;
  #|       }
  #|       case "mbt_wasm_last_blob_ptr": return blobPtr;
  #|       case "mbt_wasm_last_blob_len": return blobLen;
  #|       case "mbt_wasm_last_blob_free":
  #|         if (blobPtr) free(blobPtr);
  #|         blobPtr = 0; blobLen = 0; return 0;
  #|       case "mbt_wasm_last_handle": return lastHandle;
  #|       case "mbt_wasm_last_i64_lo": return Number(lastI64 & 0xffffffffn) | 0;
  #|       case "mbt_wasm_last_i64_hi": return Number((lastI64 >> 32n) & 0xffffffffn) | 0;
  #|       default: return -1347179086;
  #|     }
  #|   }
  #|   function callString(name, ...a) {
  #|     if (name === "mbt_wasm_fmt_chapter_metadata_key") return "title";
  #|     if (name === "mbt_wasm_fmt_chapter_metadata_value") {
  #|       const s = inOf(slots.get(a[0] | 0));
  #|       const ch = s && s.chapters && s.chapters[a[1] | 0];
  #|       return ch ? (ch.title || "") : "";
  #|     }
  #|     if (name === "mbt_wasm_fmt_format_name") {
  #|       const s = inOf(slots.get(a[0] | 0)); return s ? s.formatName : "";
  #|     }
  #|     if (name === "mbt_wasm_fmt_output_format_name") {
  #|       const s = outOf(slots.get(a[0] | 0)); return s ? s.formatName : "";
  #|     }
  #|     if (name === "mbt_wasm_fmt_stream_codec_name") {
  #|       const s = inOf(slots.get(a[0] | 0));
  #|       return s && (a[1] | 0) === 0 ? s.codecName : "";
  #|     }
  #|     if (name === "mbt_wasm_fmt_stream_metadata_key") {
  #|       const s = inOf(slots.get(a[0] | 0));
  #|       const e = s && s.meta[a[2] | 0];
  #|       return e ? e[0] : "";
  #|     }
  #|     if (name === "mbt_wasm_fmt_stream_metadata_value") {
  #|       const s = inOf(slots.get(a[0] | 0));
  #|       const e = s && s.meta[a[2] | 0];
  #|       return e ? e[1] : "";
  #|     }
  #|     if (name === "mbt_wasm_fmt_stream_metadata_get") {
  #|       const s = inOf(slots.get(a[0] | 0));
  #|       const key = readStr(a[2], a[3]);
  #|       const e = s && s.meta.find((kv) => kv[0] === key);
  #|       return e ? e[1] : "";
  #|     }
  #|     return "";
  #|   }
  #|   globalThis.__mbt_ffmpeg_wasm = {
  #|     ready: true, allocBytes, readBytes, free,
  #|     errorMessage: (c) => "mock error " + c,
  #|     call, callString,
  #|     _test: { prev, live, slots },
  #|   };
  #| }

///|
extern "js" fn js_avformat_leak_count() -> Int32 =
  #| () => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   if (!b || !b._test) return -1;
  #|   return (b._test.live.size + b._test.slots.size) | 0;
  #| }

///|
extern "js" fn js_reset_ffmpeg_wasm() -> Unit =
  #| () => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   const prev = b && b._test ? b._test.prev : undefined;
  #|   if (prev === undefined) delete globalThis.__mbt_ffmpeg_wasm;
  #|   else globalThis.__mbt_ffmpeg_wasm = prev;
  #| }

///|
test "AvFormat (js): media type and seek flag constants" {
  assert_eq(@AvFormat.AVMEDIA_TYPE_AUDIO, 1)
  assert_eq(@AvFormat.AVMEDIA_TYPE_VIDEO, 0)
  assert_eq(@AvFormat.AVSEEK_FLAG_BACKWARD, 1)
  assert_eq(@AvFormat.AVSEEK_FLAG_BYTE, 2)
  assert_eq(@AvFormat.AVSEEK_FLAG_ANY, 4)
  assert_eq(@AvFormat.AVSEEK_FLAG_FRAME, 8)
  assert_eq(@AvFormat.version_major(), 0U)
}

///|
test "AvFormat (js): open_input reports NotInitialized when Wasm not loaded" {
  js_reset_ffmpeg_wasm()
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_input(@utf8.encode("tone.wav"))
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized error on uninitialized js-wasm")
  }
}

///|
test "AvFormat (js): open_input_bytes reports NotInitialized when Wasm not loaded" {
  js_reset_ffmpeg_wasm()
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_input_bytes(b"\x00\x01\x02\x03")
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized from open_input_bytes")
  }
}

///|
test "AvFormat (js): mux APIs report NotInitialized when Wasm not loaded" {
  js_reset_ffmpeg_wasm()
  let err_path : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_output_path(@utf8.encode("out.wav"))
    None
  } catch {
    e => Some(e)
  }
  match err_path {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized from open_output_path")
  }
  let err_bytes : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_output_bytes("wav")
    None
  } catch {
    e => Some(e)
  }
  match err_bytes {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized from open_output_bytes")
  }
}

///|
test "AvFormat (js): empty open_input_bytes is EINVAL even with a mock bridge" {
  js_reset_ffmpeg_wasm()
  js_install_avformat_handle_mock()
  let empty_err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_input_bytes(Bytes::make(0, b'\x00'))
    None
  } catch {
    e => Some(e)
  }
  match empty_err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) =>
      assert_eq(code, @FfmpegRuntime.averror_einval())
    None => abort("empty buffer must raise EINVAL even with a mock bridge")
  }
  js_reset_ffmpeg_wasm()
}

///|
test "AvFormat (js): mock handle-table demux/mux dispatch, zero leaks" {
  js_reset_ffmpeg_wasm()
  js_install_avformat_handle_mock()
  assert_eq(@AvFormat.version_major(), 60U)
  let ctx = @AvFormat.open_input_bytes(b"\x52\x49\x46\x46", format_hint="wav")
  assert_eq(ctx.stream_count(), 1)
  assert_eq(ctx.format_name(), Some("wav"))
  assert_eq(ctx.stream_codec_name(0), Some("pcm_s16le"))
  assert_eq(ctx.stream_codec_id(0), Some(65536))
  assert_eq(ctx.stream_media_type(0), Some(@AvFormat.AVMEDIA_TYPE_AUDIO))
  assert_eq(ctx.find_best_stream(@AvFormat.AVMEDIA_TYPE_AUDIO), Some(0))
  assert_eq(ctx.find_best_stream(@AvFormat.AVMEDIA_TYPE_VIDEO), None)
  match ctx.stream_time_base(0) {
    Some(tb) => {
      assert_eq(tb.num, 1L)
      assert_eq(tb.den, 44100L)
    }
    None => abort("expected time base")
  }
  assert_eq(ctx.duration(), Some(100000L))
  assert_eq(ctx.stream_metadata_get(0, "title"), Some("tone"))
  let meta = ctx.stream_metadata(0)
  assert_eq(meta.count(), 1)
  meta.close()
  ctx.seek_frame(0, 0L, 0)
  match ctx.read_packet() {
    Some(pkt) => {
      assert_eq(pkt.stream_index(), 0)
      assert_true(pkt.size() > 0)
      pkt.close()
    }
    None => abort("expected demuxed packet")
  }
  assert_true(ctx.read_packet() is None)
  ctx.close()
  ctx.close()

  let out = @AvFormat.open_output_bytes("wav")
  assert_eq(out.format_name(), Some("wav"))
  let idx = out.add_stream(@AvCodec.AV_CODEC_ID_PCM_S16LE)
  assert_eq(idx, 0)
  assert_eq(out.stream_count(), 1)
  out.set_stream_time_base(idx, @AvUtil.Rational::new(1L, 44100L))
  out.set_stream_audio(idx, 44100, 1)
  let vidx = out.add_stream(@AvCodec.AV_CODEC_ID_MPEG4)
  out.set_stream_video(
    vidx,
    @AvCodec.AV_CODEC_ID_MPEG4,
    160,
    120,
    @AvUtil.PIX_FMT_YUV420P,
    1,
    25,
    bit_rate=400_000L,
  )
  assert_eq(out.stream_width(vidx), Some(160))
  assert_eq(out.stream_height(vidx), Some(120))
  out.set_stream_extradata(vidx, b"\x00\x00\x01\x20")
  let par = @AvCodec.CodecParameters::new()
  out.copy_codec_parameters(vidx, par)
  out.set_stream_codec_parameters(vidx, par)
  par.close()
  out.write_header()
  let pkt = @AvCodec.Packet::with_data(b"\x00\x00\x01\x00")
  pkt.set_stream_index(0)
  out.write_packet(pkt)
  out.interleaved_write_frame(pkt)
  pkt.close()
  out.write_trailer()
  let blob = out.finalize()
  assert_eq(blob, b"RIFF")
  assert_eq(js_avformat_leak_count(), 0)
  js_reset_ffmpeg_wasm()
}

///|
test "AvFormat (js): set_stream_video reports NotInitialized without Wasm" {
  js_reset_ffmpeg_wasm()
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_output_bytes("mp4")
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized from open_output_bytes")
  }
}

///|
test "AvFormat (js): set_stream_video validation and mock bridge" {
  js_reset_ffmpeg_wasm()
  js_install_avformat_handle_mock()
  let out = @AvFormat.open_output_bytes("mp4")
  let idx = out.add_stream(@AvCodec.AV_CODEC_ID_MPEG4)
  let err_w : @FfmpegRuntime.FFmpegError? = try {
    out.set_stream_video(idx, @AvCodec.AV_CODEC_ID_MPEG4, 0, 120, 0, 1, 25)
    None
  } catch {
    e => Some(e)
  }
  match err_w {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("width <= 0 must raise EINVAL")
  }
  let err_h : @FfmpegRuntime.FFmpegError? = try {
    out.set_stream_video(idx, @AvCodec.AV_CODEC_ID_MPEG4, 160, -1, 0, 1, 25)
    None
  } catch {
    e => Some(e)
  }
  match err_h {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("height <= 0 must raise EINVAL")
  }
  let err_tb : @FfmpegRuntime.FFmpegError? = try {
    out.set_stream_video(idx, @AvCodec.AV_CODEC_ID_MPEG4, 160, 120, 0, 1, 0)
    None
  } catch {
    e => Some(e)
  }
  match err_tb {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("time_base_den <= 0 must raise EINVAL")
  }
  let err_idx : @FfmpegRuntime.FFmpegError? = try {
    out.set_stream_video(9, @AvCodec.AV_CODEC_ID_MPEG4, 160, 120, 0, 1, 25)
    None
  } catch {
    e => Some(e)
  }
  match err_idx {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("bad stream index must raise EINVAL")
  }
  out.set_stream_video(
    idx,
    @AvCodec.AV_CODEC_ID_MPEG4,
    320,
    240,
    @AvUtil.PIX_FMT_YUV420P,
    1,
    30,
    bit_rate=250_000L,
  )
  assert_eq(out.stream_width(idx), Some(320))
  assert_eq(out.stream_height(idx), Some(240))
  match out.stream_time_base(idx) {
    Some(tb) => {
      assert_eq(tb.num, 1L)
      assert_eq(tb.den, 30L)
    }
    None => abort("expected stored stream time base")
  }
  out.set_stream_extradata(idx, b"\x00\x00\x01\xB0")
  let par = @AvCodec.CodecParameters::new()
  out.copy_codec_parameters(idx, par)
  out.set_stream_codec_parameters(idx, par)
  par.close()
  out.close()
  let err_closed : @FfmpegRuntime.FFmpegError? = try {
    out.set_stream_video(0, @AvCodec.AV_CODEC_ID_MPEG4, 160, 120, 0, 1, 25)
    None
  } catch {
    e => Some(e)
  }
  match err_closed {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("set_stream_video after close must raise")
  }
  assert_eq(out.stream_width(0), None)
  js_reset_ffmpeg_wasm()
}

///|
test "AvFormat (js): open_path reports Unsupported without Wasm" {
  js_reset_ffmpeg_wasm()
  let err_in : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.InputContext::open_path("tone.wav")
    None
  } catch {
    e => Some(e)
  }
  match err_in {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.Unsupported)
    None => abort("expected Unsupported from InputContext::open_path")
  }
  let err_out : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.OutputContext::open_path("out.wav", format_name="wav")
    None
  } catch {
    e => Some(e)
  }
  match err_out {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.Unsupported)
    None => abort("expected Unsupported from OutputContext::open_path")
  }
}

///|
test "AvFormat (js): open_path and set_timeout_ms via mock MEMFS" {
  js_reset_ffmpeg_wasm()
  js_install_avformat_handle_mock()
  let ctx = @AvFormat.InputContext::open_path("/tmp/tone.wav")
  ctx.set_timeout_ms(1500L)
  assert_eq(ctx.stream_count(), 1)
  assert_eq(ctx.stream_codec_name(0), Some("pcm_s16le"))
  ctx.close()
  let out = @AvFormat.OutputContext::open_path(
    "/tmp/out.wav",
    format_name="wav",
  )
  assert_eq(out.format_name(), Some("wav"))
  out.close()
  js_reset_ffmpeg_wasm()
}

///|
test "AvFormat (js): custom IO callbacks and chapters via mock Wasm" {
  js_reset_ffmpeg_wasm()
  js_install_avformat_handle_mock()
  let written : Ref[Int32] = { val: 0, }
  let out = @AvFormat.FormatOutputContext::open_custom_io("matroska", fn(
    chunk,
  ) {
    written.val = written.val + chunk.length()
    chunk.length()
  })
  out.add_chapter(
    1L,
    @AvUtil.Rational::new(1L, 1000L),
    0L,
    5000L,
    title="Intro",
  )
  out.close()
  assert_eq(written.val, 4)

  let reads : Ref[Int32] = { val: 0, }
  let seeks : Ref[Int32] = { val: 0, }
  let inp = @AvFormat.FormatContext::open_custom_io(
    fn(_max) {
      reads.val = reads.val + 1
      b"Eß£"
    },
    seek_cb=fn(_off, _w) {
      seeks.val = seeks.val + 1
      4L
    },
    format_name="matroska",
  )
  assert_eq(reads.val, 1)
  assert_eq(seeks.val, 1)
  let chs = inp.chapters()
  assert_eq(chs.length(), 1)
  assert_eq(chs[0].id, 1L)
  assert_eq(chs[0].metadata.length(), 1)
  assert_eq(chs[0].metadata[0].0, "title")
  assert_eq(chs[0].metadata[0].1, "Intro")
  inp.close()
  js_reset_ffmpeg_wasm()
}
