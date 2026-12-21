// port-status: accepted

///|
test "AvCodec (js): Packet data round-trip and close" {
  let pkt = @AvCodec.Packet::with_data(b"\x01\x02\x03\x04")
  assert_eq(pkt.size(), 4)
  assert_eq(pkt.data(), b"\x01\x02\x03\x04")
  pkt.unref()
  assert_eq(pkt.size(), 0)
  pkt.close()
  assert_true(pkt.is_closed())
  assert_eq(@AvCodec.codec_name(@AvCodec.AV_CODEC_ID_PCM_S16LE), "pcm_s16le")
}

///|
test "AvCodec (js): Packet from_bytes, duration, rescale_ts" {
  let pkt = @AvCodec.Packet::from_bytes(b"\xaa\xbb")
  assert_eq(pkt.data_bytes(), b"\xaa\xbb")
  pkt.set_pts(50L)
  pkt.set_dts(40L)
  pkt.set_duration(10L)
  pkt.set_stream_index(2)
  pkt.set_flags(@AvCodec.AV_PKT_FLAG_KEY)
  assert_eq(pkt.duration(), 10L)
  assert_eq(pkt.stream_index(), 2)
  let src = @AvUtil.Rational::new(1L, 50L)
  let dst = @AvUtil.Rational::new(1L, 25L)
  pkt.rescale_ts(src, dst)
  assert_eq(pkt.pts(), 25L)
  assert_eq(pkt.dts(), 20L)
  assert_eq(pkt.duration(), 5L)
  pkt.close()
  let err : @FfmpegRuntime.FFmpegError? = try {
    pkt.set_duration(1L)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("set_duration on closed packet must raise")
  }
}

///|
test "AvCodec (js): CodecParameters fields and close" {
  let par = @AvCodec.CodecParameters::new()
  assert_false(par.is_closed())
  assert_eq(par.codec_type(), @AvCodec.AVMEDIA_TYPE_UNKNOWN)
  assert_eq(par.codec_id(), @AvCodec.AV_CODEC_ID_NONE)
  assert_eq(par.width(), 0)
  assert_eq(par.height(), 0)
  assert_eq(par.sample_rate(), 0)
  assert_eq(par.channels(), 0)
  assert_eq(par.nb_channels(), 0)
  assert_eq(par.bit_rate(), 0L)
  assert_eq(par.extradata().length(), 0)
  par.close()
  par.close()
  assert_true(par.is_closed())
}

///|
test "AvCodec (js): find_encoder / find_decoder well-known codecs" {
  match @AvCodec.Codec::find_encoder(@AvCodec.AV_CODEC_ID_PCM_S16LE) {
    Some(c) => {
      assert_eq(c.name(), "pcm_s16le")
      assert_eq(c.codec_type(), @AvCodec.AVMEDIA_TYPE_AUDIO)
    }
    None => abort("pcm_s16le encoder must resolve without Wasm")
  }
  match @AvCodec.find_encoder_by_name(@utf8.encode("mpeg4")) {
    Some(c) => assert_eq(c.id(), @AvCodec.AV_CODEC_ID_MPEG4)
    None => abort("mpeg4 encoder must resolve without Wasm")
  }
  match @AvCodec.find_decoder(@AvCodec.AV_CODEC_ID_AAC) {
    Some(c) => assert_eq(c.name(), "aac")
    None => abort("aac decoder must resolve without Wasm")
  }
  match @AvCodec.find_encoder(@AvCodec.AV_CODEC_ID_NONE) {
    Some(_) => abort("NONE must not resolve")
    None => ()
  }
  let nul_name : Bytes = [97, 0, 98]
  match @AvCodec.find_encoder_by_name(nul_name) {
    Some(_) => abort("interior NUL must not resolve")
    None => ()
  }
}

///|
test "AvCodec (js): CodecContext config, parameters, open_with_options" {
  let codec = match @AvCodec.find_encoder(@AvCodec.AV_CODEC_ID_PCM_S16LE) {
    Some(c) => c
    None => abort("pcm encoder")
  }
  let ctx = @AvCodec.CodecContext::new(codec)
  assert_false(ctx.is_open())
  ctx.set_sample_rate(48000)
  ctx.set_channels(2)
  ctx.set_sample_fmt(@AvCodec.SAMPLE_FMT_S16)
  ctx.set_bit_rate(1536000L)
  ctx.set_time_base(@AvUtil.Rational::new(1L, 48000L))
  assert_eq(ctx.sample_rate(), 48000)
  assert_eq(ctx.channels(), 2)
  assert_eq(ctx.channel_layout(), @AvCodec.CHANNEL_LAYOUT_STEREO)
  let dict = @AvUtil.Dictionary::new()
  dict.set("unused", "opt")
  ctx.open_with_options(codec, Some(dict))
  assert_true(ctx.is_open())
  let par = ctx.parameters_from_context()
  assert_eq(par.codec_id(), @AvCodec.AV_CODEC_ID_PCM_S16LE)
  assert_eq(par.sample_rate(), 48000)
  assert_eq(par.channels(), 2)
  let dec_codec = match @AvCodec.find_decoder(@AvCodec.AV_CODEC_ID_PCM_S16LE) {
    Some(c) => c
    None => abort("pcm decoder")
  }
  let dec = @AvCodec.CodecContext::new(dec_codec)
  dec.from_parameters(par)
  dec.open(dec_codec)
  assert_eq(dec.sample_rate(), 48000)
  ctx.close()
  ctx.close()
  assert_true(ctx.is_closed())
  assert_false(ctx.is_open())
}

///|
test "AvCodec (js): pcm_s16le in-memory encode -> decode round-trip" {
  let enc_codec = match
    @AvCodec.find_encoder_by_name(@utf8.encode("pcm_s16le")) {
    Some(c) => c
    None => abort("pcm encoder")
  }
  let enc = @AvCodec.CodecContext::new(enc_codec)
  enc.set_sample_rate(44100)
  enc.set_channels(1)
  enc.set_sample_fmt(@AvCodec.SAMPLE_FMT_S16)
  enc.open_encoder(enc_codec)
  let frame = enc.new_frame(8)
  frame.copy_plane_from(0, b"\x00\x00\x01\x00\xff\xff\x00\x80")
  enc.send_frame(Some(frame))
  let pkt = match enc.receive_packet() {
    @AvCodec.ReceivePacketOutcome::Packet(p) => p
    @AvCodec.ReceivePacketOutcome::Eagain => abort("expected pcm packet")
    @AvCodec.ReceivePacketOutcome::Eof => abort("expected pcm packet, not EOF")
  }
  assert_true(pkt.size() > 0)
  enc.send_frame(None)
  match enc.receive_packet() {
    @AvCodec.ReceivePacketOutcome::Eof => ()
    @AvCodec.ReceivePacketOutcome::Eagain => ()
    @AvCodec.ReceivePacketOutcome::Packet(_) => abort("flush should drain")
  }

  let dec_codec = match @AvCodec.find_decoder(@AvCodec.AV_CODEC_ID_PCM_S16LE) {
    Some(c) => c
    None => abort("pcm decoder")
  }
  let dec = @AvCodec.CodecContext::new(dec_codec)
  dec.set_sample_rate(44100)
  dec.set_channels(1)
  dec.open(dec_codec)
  dec.send_packet(Some(pkt))
  match dec.receive_frame_outcome() {
    @AvCodec.ReceiveOutcome::Frame(out) => assert_true(out.nb_samples() > 0)
    @AvCodec.ReceiveOutcome::Eagain => abort("expected pcm frame")
    @AvCodec.ReceiveOutcome::Eof => abort("expected pcm frame, not EOF")
  }
  dec.flush_buffers()
  match dec.receive_frame_outcome() {
    @AvCodec.ReceiveOutcome::Eagain => ()
    @AvCodec.ReceiveOutcome::Eof => ()
    @AvCodec.ReceiveOutcome::Frame(_) =>
      abort("flush_buffers must drop pending")
  }
}

///|
test "AvCodec (js): mpeg4 send_frame reports NotInitialized without Wasm" {
  let codec = match @AvCodec.find_encoder(@AvCodec.AV_CODEC_ID_MPEG4) {
    Some(c) => c
    None => abort("mpeg4 encoder")
  }
  let ctx = @AvCodec.CodecContext::new(codec)
  ctx.set_width(16)
  ctx.set_height(16)
  ctx.set_pix_fmt(@AvUtil.PIX_FMT_YUV420P)
  ctx.set_time_base(@AvUtil.Rational::new(1L, 25L))
  ctx.open(codec)
  let err : @FfmpegRuntime.FFmpegError? = try {
    ctx.send_frame(None)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("mpeg4 encode must be NotInitialized without Wasm")
  }
  let recv_err : @FfmpegRuntime.FFmpegError? = try {
    let _ = ctx.receive_packet()
    None
  } catch {
    e => Some(e)
  }
  match recv_err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("mpeg4 receive_packet must be NotInitialized without Wasm")
  }
}

///|
test "AvCodec (js): send/receive before open raise EINVAL" {
  let codec = match @AvCodec.find_decoder(@AvCodec.AV_CODEC_ID_PCM_S16LE) {
    Some(c) => c
    None => abort("pcm decoder")
  }
  let ctx = @AvCodec.CodecContext::new(codec)
  let err : @FfmpegRuntime.FFmpegError? = try {
    ctx.send_packet(None)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("send_packet before open must raise EINVAL")
  }
}

///|
extern "js" fn js_install_avcodec_handle_mock() -> Unit =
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
  #|   const EAGAIN = -11;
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
  #|   function codecOf(s) {
  #|     return s && s.kind === "codec" ? s : null;
  #|   }
  #|   function pktOf(s) {
  #|     return s && s.kind === "packet" ? s : null;
  #|   }
  #|   function frmOf(s) {
  #|     return s && s.kind === "frame" ? s : null;
  #|   }
  #|   const decIds = new Set([65536, 86018, 12, 27, 13]);
  #|   const encIds = new Set([65536, 12, 13]);
  #|   const nameToId = { pcm_s16le: 65536, aac: 86018, mpeg4: 12, h264: 27, rawvideo: 13 };
  #|   function codecName(id) {
  #|     id |= 0;
  #|     if (id === 65536) return "pcm_s16le";
  #|     if (id === 86018) return "aac";
  #|     if (id === 12) return "mpeg4";
  #|     if (id === 27) return "h264";
  #|     if (id === 13) return "rawvideo";
  #|     if (id === 0) return "none";
  #|     return "unknown";
  #|   }
  #|   function call(name, ...a) {
  #|     switch (name) {
  #|       case "mbt_wasm_avcodec_version": return (61 << 16) | (3 << 8) | 100;
  #|       case "mbt_wasm_avcodec_find_decoder": return decIds.has(a[0] | 0) ? 1 : 0;
  #|       case "mbt_wasm_avcodec_find_encoder": return encIds.has(a[0] | 0) ? 1 : 0;
  #|       case "mbt_wasm_avcodec_find_decoder_by_name": return nameToId[readStr(a[0], a[1])] || 0;
  #|       case "mbt_wasm_avcodec_find_encoder_by_name": {
  #|         const s = readStr(a[0], a[1]);
  #|         return s === "pcm_s16le" || s === "mpeg4" || s === "rawvideo" ? nameToId[s] : 0;
  #|       }
  #|       case "mbt_wasm_avcodec_alloc_context":
  #|         return allocSlot({
  #|           kind: "codec", codecId: a[0] | 0, encoder: (a[1] | 0) !== 0,
  #|           opened: false, sampleRate: 0, channels: 0, width: 0, height: 0,
  #|           pixFmt: -1, sampleFmt: -1, bitRate: 0n, gop: 0, maxB: 0,
  #|           tbNum: 0, tbDen: 0, pending: null, eof: false,
  #|         });
  #|       case "mbt_wasm_avcodec_open": {
  #|         const c = codecOf(slots.get(a[0] | 0));
  #|         if (!c || c.opened) return EINVAL;
  #|         c.opened = true; return 0;
  #|       }
  #|       case "mbt_wasm_avcodec_close": slots.delete(a[0] | 0); return 0;
  #|       case "mbt_wasm_avcodec_is_open": {
  #|         const c = codecOf(slots.get(a[0] | 0));
  #|         return c && c.opened ? 1 : 0;
  #|       }
  #|       case "mbt_wasm_avcodec_flush_buffers": {
  #|         const c = codecOf(slots.get(a[0] | 0));
  #|         if (!c || !c.opened) return EINVAL;
  #|         c.pending = null; c.eof = false; return 0;
  #|       }
  #|       case "mbt_wasm_avcodec_set_width":
  #|       case "mbt_wasm_avcodec_set_height":
  #|       case "mbt_wasm_avcodec_set_sample_rate":
  #|       case "mbt_wasm_avcodec_set_channels": {
  #|         const c = codecOf(slots.get(a[0] | 0));
  #|         if (!c || c.opened || (a[1] | 0) <= 0) return EINVAL;
  #|         if (name.endsWith("width")) c.width = a[1] | 0;
  #|         else if (name.endsWith("height")) c.height = a[1] | 0;
  #|         else if (name.endsWith("sample_rate")) c.sampleRate = a[1] | 0;
  #|         else c.channels = a[1] | 0;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avcodec_set_pix_fmt":
  #|       case "mbt_wasm_avcodec_set_sample_fmt":
  #|       case "mbt_wasm_avcodec_set_gop_size":
  #|       case "mbt_wasm_avcodec_set_max_b_frames": {
  #|         const c = codecOf(slots.get(a[0] | 0));
  #|         if (!c || c.opened) return EINVAL;
  #|         if (name.endsWith("pix_fmt")) c.pixFmt = a[1] | 0;
  #|         else if (name.endsWith("sample_fmt")) c.sampleFmt = a[1] | 0;
  #|         else if (name.endsWith("gop_size")) c.gop = a[1] | 0;
  #|         else c.maxB = a[1] | 0;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avcodec_set_bit_rate": {
  #|         const c = codecOf(slots.get(a[0] | 0));
  #|         if (!c || c.opened) return EINVAL;
  #|         c.bitRate = joinI64(a[1], a[2]); return 0;
  #|       }
  #|       case "mbt_wasm_avcodec_set_channel_layout": {
  #|         const c = codecOf(slots.get(a[0] | 0));
  #|         if (!c || c.opened) return EINVAL;
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avcodec_set_time_base": {
  #|         const c = codecOf(slots.get(a[0] | 0));
  #|         if (!c || c.opened || (a[2] | 0) === 0) return EINVAL;
  #|         c.tbNum = a[1] | 0; c.tbDen = a[2] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_packet_new":
  #|         return allocSlot({ kind: "packet", data: new Uint8Array(0), pts: NOPTS, dts: NOPTS, streamIndex: 0, flags: 0 });
  #|       case "mbt_wasm_packet_close": slots.delete(a[0] | 0); return 0;
  #|       case "mbt_wasm_packet_unref": {
  #|         const p = pktOf(slots.get(a[0] | 0));
  #|         if (!p) return EINVAL;
  #|         p.data = new Uint8Array(0); return 0;
  #|       }
  #|       case "mbt_wasm_packet_size": {
  #|         const p = pktOf(slots.get(a[0] | 0));
  #|         return p ? p.data.length : 0;
  #|       }
  #|       case "mbt_wasm_packet_stream_index": {
  #|         const p = pktOf(slots.get(a[0] | 0));
  #|         return p ? p.streamIndex : 0;
  #|       }
  #|       case "mbt_wasm_packet_flags": {
  #|         const p = pktOf(slots.get(a[0] | 0));
  #|         return p ? p.flags : 0;
  #|       }
  #|       case "mbt_wasm_packet_pts": {
  #|         const p = pktOf(slots.get(a[0] | 0));
  #|         lastI64 = p ? p.pts : NOPTS; return 0;
  #|       }
  #|       case "mbt_wasm_packet_dts": {
  #|         const p = pktOf(slots.get(a[0] | 0));
  #|         lastI64 = p ? p.dts : NOPTS; return 0;
  #|       }
  #|       case "mbt_wasm_packet_set_stream_index": {
  #|         const p = pktOf(slots.get(a[0] | 0));
  #|         if (!p) return EINVAL; p.streamIndex = a[1] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_packet_set_flags": {
  #|         const p = pktOf(slots.get(a[0] | 0));
  #|         if (!p) return EINVAL; p.flags = a[1] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_packet_set_pts": {
  #|         const p = pktOf(slots.get(a[0] | 0));
  #|         if (!p) return EINVAL; p.pts = joinI64(a[1], a[2]); return 0;
  #|       }
  #|       case "mbt_wasm_packet_set_dts": {
  #|         const p = pktOf(slots.get(a[0] | 0));
  #|         if (!p) return EINVAL; p.dts = joinI64(a[1], a[2]); return 0;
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
  #|       case "mbt_wasm_frame_new":
  #|         return allocSlot({ kind: "frame", width: 0, height: 0, format: -1, nbSamples: 0, sampleRate: 0, planes: [] });
  #|       case "mbt_wasm_frame_close": slots.delete(a[0] | 0); return 0;
  #|       case "mbt_wasm_frame_set_width": {
  #|         const f = frmOf(slots.get(a[0] | 0)); if (!f) return EINVAL; f.width = a[1] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_frame_set_height": {
  #|         const f = frmOf(slots.get(a[0] | 0)); if (!f) return EINVAL; f.height = a[1] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_frame_set_format": {
  #|         const f = frmOf(slots.get(a[0] | 0)); if (!f) return EINVAL; f.format = a[1] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_frame_set_nb_samples": {
  #|         const f = frmOf(slots.get(a[0] | 0)); if (!f) return EINVAL; f.nbSamples = a[1] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_frame_set_sample_rate": {
  #|         const f = frmOf(slots.get(a[0] | 0)); if (!f) return EINVAL; f.sampleRate = a[1] | 0; return 0;
  #|       }
  #|       case "mbt_wasm_frame_width": { const f = frmOf(slots.get(a[0] | 0)); return f ? f.width : 0; }
  #|       case "mbt_wasm_frame_height": { const f = frmOf(slots.get(a[0] | 0)); return f ? f.height : 0; }
  #|       case "mbt_wasm_frame_format": { const f = frmOf(slots.get(a[0] | 0)); return f ? f.format : -1; }
  #|       case "mbt_wasm_frame_nb_samples": { const f = frmOf(slots.get(a[0] | 0)); return f ? f.nbSamples : 0; }
  #|       case "mbt_wasm_frame_sample_rate": { const f = frmOf(slots.get(a[0] | 0)); return f ? f.sampleRate : 0; }
  #|       case "mbt_wasm_frame_get_buffer": {
  #|         const f = frmOf(slots.get(a[0] | 0));
  #|         if (!f) return EINVAL;
  #|         const n = f.nbSamples > 0 ? f.nbSamples * 2 : Math.max(0, f.width * f.height);
  #|         f.planes = [new Uint8Array(n)];
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_frame_has_plane": {
  #|         const f = frmOf(slots.get(a[0] | 0));
  #|         return f && f.planes && f.planes[a[1] | 0] ? 1 : 0;
  #|       }
  #|       case "mbt_wasm_frame_plane_size": {
  #|         const f = frmOf(slots.get(a[0] | 0));
  #|         const p = f && f.planes && f.planes[a[1] | 0];
  #|         return p ? p.length : 0;
  #|       }
  #|       case "mbt_wasm_frame_copy_plane_from": {
  #|         const f = frmOf(slots.get(a[0] | 0));
  #|         if (!f) return EINVAL;
  #|         const src = heap.get(a[2] | 0);
  #|         const len = a[3] | 0;
  #|         if (!f.planes) f.planes = [];
  #|         f.planes[a[1] | 0] = src ? src.slice(0, len) : new Uint8Array(0);
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_frame_copy_plane_to": {
  #|         const f = frmOf(slots.get(a[0] | 0));
  #|         if (!f) return EINVAL;
  #|         const plane = (f.planes && f.planes[a[1] | 0]) || new Uint8Array(0);
  #|         const dest = heap.get(a[2] | 0);
  #|         const n = Math.min(plane.length, a[3] | 0);
  #|         if (dest) dest.set(plane.subarray(0, n));
  #|         return n;
  #|       }
  #|       case "mbt_wasm_avcodec_send_packet": {
  #|         const c = codecOf(slots.get(a[0] | 0));
  #|         if (!c || !c.opened) return EINVAL;
  #|         const ph = a[1] | 0;
  #|         if (ph === 0) { c.eof = true; return 0; }
  #|         const p = pktOf(slots.get(ph));
  #|         if (!p) return EINVAL;
  #|         if (c.pending) return EAGAIN;
  #|         c.pending = { kind: "frame", data: p.data.slice(), samples: Math.max(1, (p.data.length / 2) | 0) };
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avcodec_receive_frame": {
  #|         const c = codecOf(slots.get(a[0] | 0));
  #|         if (!c || !c.opened) return EINVAL;
  #|         lastHandle = 0;
  #|         if (c.pending && c.pending.kind === "frame") {
  #|           lastHandle = allocSlot({
  #|             kind: "frame", width: 0, height: 0, format: 1,
  #|             nbSamples: c.pending.samples, sampleRate: c.sampleRate,
  #|             planes: [c.pending.data],
  #|           });
  #|           c.pending = null;
  #|           return 0;
  #|         }
  #|         return c.eof ? EOF : EAGAIN;
  #|       }
  #|       case "mbt_wasm_avcodec_send_frame": {
  #|         const c = codecOf(slots.get(a[0] | 0));
  #|         if (!c || !c.opened) return EINVAL;
  #|         const fh = a[1] | 0;
  #|         if (fh === 0) { c.eof = true; return 0; }
  #|         const f = frmOf(slots.get(fh));
  #|         if (!f) return EINVAL;
  #|         if (c.pending) return EAGAIN;
  #|         const plane = (f.planes && f.planes[0]) || new Uint8Array(0);
  #|         c.pending = { kind: "packet", data: plane.slice() };
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_avcodec_receive_packet": {
  #|         const c = codecOf(slots.get(a[0] | 0));
  #|         if (!c || !c.opened) return EINVAL;
  #|         lastHandle = 0;
  #|         if (c.pending && c.pending.kind === "packet") {
  #|           lastHandle = allocSlot({
  #|             kind: "packet", data: c.pending.data, pts: 0n, dts: 0n,
  #|             streamIndex: 0, flags: 1,
  #|           });
  #|           c.pending = null;
  #|           return 0;
  #|         }
  #|         return c.eof ? EOF : EAGAIN;
  #|       }
  #|       case "mbt_wasm_bsf_exists": {
  #|         const s = readStr(a[0], a[1]);
  #|         return s === "null" || s === "h264_mp4toannexb" ? 1 : 0;
  #|       }
  #|       case "mbt_wasm_bsf_new": {
  #|         const s = readStr(a[0], a[1]);
  #|         if (s !== "null" && s !== "h264_mp4toannexb") return -2;
  #|         return allocSlot({ kind: "bsf", name: s, inited: false, pending: null, eof: false });
  #|       }
  #|       case "mbt_wasm_bsf_set_par_in": {
  #|         const b = slots.get(a[0] | 0);
  #|         return b && b.kind === "bsf" ? 0 : EINVAL;
  #|       }
  #|       case "mbt_wasm_bsf_init": {
  #|         const b = slots.get(a[0] | 0);
  #|         if (!b || b.kind !== "bsf") return EINVAL;
  #|         b.inited = true; return 0;
  #|       }
  #|       case "mbt_wasm_bsf_send_packet": {
  #|         const b = slots.get(a[0] | 0);
  #|         if (!b || b.kind !== "bsf" || !b.inited) return EINVAL;
  #|         const ph = a[1] | 0;
  #|         if (ph === 0) { b.eof = true; return 0; }
  #|         const p = pktOf(slots.get(ph));
  #|         if (!p) return EINVAL;
  #|         b.pending = { data: p.data.slice(), pts: p.pts, dts: p.dts };
  #|         return 0;
  #|       }
  #|       case "mbt_wasm_bsf_receive_packet": {
  #|         const b = slots.get(a[0] | 0);
  #|         if (!b || b.kind !== "bsf") return EINVAL;
  #|         lastHandle = 0;
  #|         if (b.pending) {
  #|           lastHandle = allocSlot({
  #|             kind: "packet", data: b.pending.data, pts: b.pending.pts,
  #|             dts: b.pending.dts, streamIndex: 0, flags: 0,
  #|           });
  #|           b.pending = null;
  #|           return 0;
  #|         }
  #|         return b.eof ? EOF : EAGAIN;
  #|       }
  #|       case "mbt_wasm_bsf_flush": {
  #|         const b = slots.get(a[0] | 0);
  #|         if (!b || b.kind !== "bsf") return EINVAL;
  #|         b.eof = false; return 0;
  #|       }
  #|       case "mbt_wasm_bsf_close": slots.delete(a[0] | 0); return 0;
  #|       default: return -1347179086;
  #|     }
  #|   }
  #|   function callString(name, ...a) {
  #|     if (name === "mbt_wasm_avcodec_name") return codecName(a[0] | 0);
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
extern "js" fn js_avcodec_leak_count() -> Int32 =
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
test "AvCodec (js): mock handle-table dispatch, send/receive, zero leaks" {
  js_reset_ffmpeg_wasm()
  js_install_avcodec_handle_mock()
  assert_eq(@AvCodec.version_major(), 61U)
  assert_eq(@AvCodec.codec_name(@AvCodec.AV_CODEC_ID_PCM_S16LE), "pcm_s16le")
  match @AvCodec.find_decoder(@AvCodec.AV_CODEC_ID_PCM_S16LE) {
    Some(c) => assert_eq(c.name(), "pcm_s16le")
    None => abort("mock decoder")
  }
  match @AvCodec.find_encoder_by_name(@utf8.encode("pcm_s16le")) {
    Some(c) => assert_eq(c.id(), @AvCodec.AV_CODEC_ID_PCM_S16LE)
    None => abort("mock encoder by name")
  }
  match @AvCodec.find_encoder(@AvCodec.AV_CODEC_ID_NONE) {
    Some(_) => abort("NONE must miss")
    None => ()
  }

  let enc_codec = match @AvCodec.find_encoder(@AvCodec.AV_CODEC_ID_PCM_S16LE) {
    Some(c) => c
    None => abort("pcm encoder")
  }
  let enc = @AvCodec.CodecContext::new(enc_codec)
  enc.set_sample_rate(44100)
  enc.set_channels(1)
  enc.set_sample_fmt(@AvCodec.SAMPLE_FMT_S16)
  enc.set_bit_rate(1411200L)
  enc.set_time_base(@AvUtil.Rational::new(1L, 44100L))
  enc.open(enc_codec)
  assert_true(enc.is_open())
  let frame = enc.new_frame(4)
  frame.copy_plane_from(0, b"\x00\x00\x01\x00\xff\xff\x00\x80")
  enc.send_frame(Some(frame))
  let pkt = match enc.receive_packet() {
    @AvCodec.ReceivePacketOutcome::Packet(p) => p
    @AvCodec.ReceivePacketOutcome::Eagain => abort("expected packet")
    @AvCodec.ReceivePacketOutcome::Eof => abort("expected packet")
  }
  assert_true(pkt.size() > 0)
  enc.send_frame(None)
  match enc.receive_packet() {
    @AvCodec.ReceivePacketOutcome::Eof => ()
    @AvCodec.ReceivePacketOutcome::Eagain => ()
    @AvCodec.ReceivePacketOutcome::Packet(_) => abort("flush should drain")
  }
  enc.close()
  enc.close()

  let dec_codec = match @AvCodec.find_decoder(@AvCodec.AV_CODEC_ID_PCM_S16LE) {
    Some(c) => c
    None => abort("pcm decoder")
  }
  let dec = @AvCodec.CodecContext::new(dec_codec)
  dec.set_sample_rate(44100)
  dec.set_channels(1)
  dec.open(dec_codec)
  dec.send_packet(Some(pkt))
  match dec.receive_frame_outcome() {
    @AvCodec.ReceiveOutcome::Frame(out) => {
      assert_true(out.nb_samples() > 0)
      out.close()
    }
    @AvCodec.ReceiveOutcome::Eagain => abort("expected frame")
    @AvCodec.ReceiveOutcome::Eof => abort("expected frame")
  }
  dec.flush_buffers()
  dec.send_packet(None)
  match dec.receive_frame_outcome() {
    @AvCodec.ReceiveOutcome::Eof => ()
    @AvCodec.ReceiveOutcome::Eagain => ()
    @AvCodec.ReceiveOutcome::Frame(_) => abort("flush eof")
  }
  dec.close()
  pkt.close()
  assert_eq(js_avcodec_leak_count(), 0)
  js_reset_ffmpeg_wasm()
}

///|
test "AvCodec (js): BitstreamFilter exists/new report empty without Wasm" {
  js_reset_ffmpeg_wasm()
  assert_false(@AvCodec.BitstreamFilter::exists("null"))
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvCodec.BitstreamFilter::new("null")
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("BitstreamFilter::new without Wasm must raise NotInitialized")
  }
}

///|
test "AvCodec (js): BitstreamFilter null pass-through and h264_mp4toannexb" {
  js_reset_ffmpeg_wasm()
  js_install_avcodec_handle_mock()
  assert_true(@AvCodec.BitstreamFilter::exists("null"))
  assert_true(@AvCodec.BitstreamFilter::exists("h264_mp4toannexb"))
  assert_false(@AvCodec.BitstreamFilter::exists("definitely-not-a-bsf-xyz"))
  let bsf = @AvCodec.BitstreamFilter::new("null")
  let par = @AvCodec.CodecParameters::new()
  bsf.set_input_parameters(par)
  bsf.init()
  let pkt = @AvCodec.Packet::with_data(b"\x00\x00\x00\x01\x67")
  pkt.set_pts(42L)
  pkt.set_dts(40L)
  bsf.send_packet(pkt)
  match bsf.receive_packet() {
    @AvCodec.ReceivePacketOutcome::Packet(out) => {
      assert_eq(out.data(), b"\x00\x00\x00\x01\x67")
      assert_eq(out.pts(), 42L)
      out.close()
    }
    @AvCodec.ReceivePacketOutcome::Eagain => abort("null bsf must pass through")
    @AvCodec.ReceivePacketOutcome::Eof => abort("null bsf must not EOF")
  }
  bsf.flush()
  bsf.close()
  pkt.close()
  par.close()
  assert_eq(js_avcodec_leak_count(), 0)
  js_reset_ffmpeg_wasm()
}

///|
test "codec context threading js parity" {
  let codec = match @AvCodec.find_encoder(@AvCodec.AV_CODEC_ID_PCM_S16LE) {
    Some(c) => c
    None => abort("pcm_s16le must exist")
  }
  let ctx = @AvCodec.CodecContext::new(codec)
  ctx.set_thread_count(4)
  assert_eq(ctx.thread_count(), 4)
  ctx.set_thread_type(@AvCodec.FF_THREAD_FRAME | @AvCodec.FF_THREAD_SLICE)
  assert_eq(ctx.thread_type(), 3)
  assert_true(ctx.hw_frames_ctx() is None)
  let neg : @FfmpegRuntime.FFmpegError? = try {
    ctx.set_thread_count(-1)
    None
  } catch {
    e => Some(e)
  }
  match neg {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("negative thread_count must fail")
  }
  ctx.close()
  assert_eq(ctx.thread_count(), 0)
  assert_eq(ctx.thread_type(), 0)
}

///|
test "packet side_data and subtitle js parity" {
  let pkt = @AvCodec.Packet::new()
  let dm = Bytes::make(36, b'K')
  pkt.add_side_data(@AvCodec.AV_PKT_DATA_DISPLAYMATRIX, dm)
  assert_eq(pkt.side_data_types().length(), 1)
  assert_eq(pkt.side_data(@AvCodec.AV_PKT_DATA_DISPLAYMATRIX), Some(dm))
  pkt.close()

  let enc = match @AvCodec.find_encoder(@AvCodec.AV_CODEC_ID_PCM_S16LE) {
    Some(c) => c
    None => abort("pcm_s16le must exist")
  }
  let ctx = @AvCodec.CodecContext::new(enc)
  ctx.set_sample_rate(44100)
  ctx.set_channels(1)
  ctx.open(enc)
  let sub : @AvCodec.Subtitle = {
    format: 1,
    start_display_time: 0U,
    end_display_time: 1000U,
    pts: 500L,
    rects: [
      {
        rect_type: @AvCodec.SUBTITLE_TEXT,
        text: "JS Subtitle",
        ass: "",
        x: 0,
        y: 0,
        w: 0,
        h: 0,
      },
    ],
  }
  let encoded = ctx.encode_subtitle(sub)
  let spkt = @AvCodec.Packet::with_data(encoded)
  spkt.set_pts(500L)
  match ctx.decode_subtitle(spkt) {
    Some(dec_sub) => {
      assert_eq(dec_sub.rects.length(), 1)
      assert_eq(dec_sub.rects[0].text, "JS Subtitle")
    }
    None => abort("expected JS subtitle decode")
  }
  spkt.close()
  ctx.close()
}
