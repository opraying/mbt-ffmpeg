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
