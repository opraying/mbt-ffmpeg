// port-status: accepted

///|
test "AvCodec: version is linked and sane" {
  assert_true(@AvCodec.version_major() >= 58U)
  assert_true(@AvCodec.version_major() != 0U)
  assert_false(@AvCodec.error_message(-2).is_empty())
}

///|
test "AvCodec: codec_name resolves well-known ids" {
  // AV_CODEC_ID_AAC == 86018, AV_CODEC_ID_NONE == 0 in current headers;
  // assert via names only to avoid hardcoding enum values across versions.
  let name = @AvCodec.codec_name(86018)
  assert_eq(name, "aac")
  assert_false(@AvCodec.codec_name(0).is_empty())
}

///|
test "AvCodec: decoder_exists distinguishes absent names" {
  assert_true(@AvCodec.decoder_exists(@utf8.encode("aac")))
  assert_false(
    @AvCodec.decoder_exists(@utf8.encode("definitely-not-a-codec-xyz")),
  )
}

///|
fn expect_decoder(name : String) -> @AvCodec.Codec {
  match @AvCodec.find_decoder_by_name(@utf8.encode(name)) {
    Some(codec) => codec
    None => abort("expected decoder for \{name}")
  }
}

///|
fn open_pcm_decoder(
  ctx : @AvCodec.CodecContext,
  codec : @AvCodec.Codec,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  // Raw PCM has no stream to copy parameters from; the decoder
  // refuses to open with a zero sample rate / no channel layout.
  ctx.set_sample_rate(44100)
  ctx.set_channels(1)
  ctx.open(codec)
}

///|
test "AvCodec: find_decoder resolves AAC and rejects AV_CODEC_ID_NONE" {
  match @AvCodec.find_decoder(@AvCodec.AV_CODEC_ID_AAC) {
    Some(codec) => {
      assert_eq(codec.name(), "aac")
      assert_eq(codec.id(), @AvCodec.AV_CODEC_ID_AAC)
    }
    None => abort("aac decoder must be registered")
  }
  match @AvCodec.find_decoder(@AvCodec.AV_CODEC_ID_NONE) {
    Some(_) => abort("AV_CODEC_ID_NONE must have no decoder")
    None => ()
  }
}

///|
test "AvCodec: find_decoder_by_name round-trips and rejects bogus/NUL" {
  let codec = expect_decoder("pcm_s16le")
  assert_eq(codec.name(), "pcm_s16le")
  assert_eq(codec.id(), @AvCodec.AV_CODEC_ID_PCM_S16LE)
  match
    @AvCodec.find_decoder_by_name(@utf8.encode("definitely-not-a-codec-xyz")) {
    Some(_) => abort("bogus codec name must not resolve")
    None => ()
  }
  let nul_name : Bytes = [97, 0, 98]
  match @AvCodec.find_decoder_by_name(nul_name) {
    Some(_) => abort("interior-NUL codec name must not resolve")
    None => ()
  }
}

///|
test "AvCodec: context opens, double-open raises EINVAL, close idempotent" {
  let codec = expect_decoder("pcm_s16le")
  let ctx = @AvCodec.CodecContext::new(codec)
  assert_false(ctx.is_open())
  ctx.set_sample_rate(44100)
  ctx.set_channels(1)
  @AvCodec.open_decoder(ctx, codec)
  assert_true(ctx.is_open())
  assert_eq(ctx.codec_id(), @AvCodec.AV_CODEC_ID_PCM_S16LE)
  let err : @FfmpegRuntime.FFmpegError? = try {
    ctx.open(codec)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("double open must raise EINVAL")
  }
  ctx.close()
  assert_false(ctx.is_open())
  ctx.close() // idempotent: second close is a no-op
  assert_false(ctx.is_open())
}

///|
test "AvCodec: send/receive before open raise EINVAL" {
  let codec = expect_decoder("pcm_s16le")
  let ctx = @AvCodec.CodecContext::new(codec)
  let send_err : @FfmpegRuntime.FFmpegError? = try {
    ctx.send_packet(None)
    None
  } catch {
    e => Some(e)
  }
  match send_err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("send_packet before open must raise EINVAL")
  }
  let recv_err : @FfmpegRuntime.FFmpegError? = try {
    let _outcome = ctx.receive_frame_outcome()
    None
  } catch {
    e => Some(e)
  }
  match recv_err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("receive_frame before open must raise EINVAL")
  }
}

///|
test "AvCodec: packet lifecycle (alloc, set_data, unref, close)" {
  let pkt = @AvCodec.Packet::new()
  assert_false(pkt.is_closed())
  assert_eq(pkt.size(), 0)
  assert_eq(pkt.data().length(), 0)
  assert_true(pkt.pts() < 0L) // AV_NOPTS_VALUE
  assert_true(pkt.dts() < 0L)
  assert_eq(pkt.stream_index(), 0)
  assert_eq(pkt.flags(), 0)
  pkt.set_data(@utf8.encode("abc"))
  assert_eq(pkt.size(), 3)
  assert_eq(pkt.data(), @utf8.encode("abc"))
  pkt.unref()
  assert_eq(pkt.size(), 0)
  assert_eq(pkt.data().length(), 0)
  assert_false(pkt.is_closed())
  // Reusable after unref.
  pkt.set_data(@utf8.encode("xy"))
  assert_eq(pkt.size(), 2)
  pkt.close()
  assert_true(pkt.is_closed())
  pkt.close() // idempotent
  assert_eq(pkt.size(), 0)
  assert_eq(pkt.data().length(), 0)
  let err : @FfmpegRuntime.FFmpegError? = try {
    pkt.set_data(@utf8.encode("nope"))
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("set_data on a closed packet must raise EINVAL")
  }
}

///|
test "AvCodec: fresh decoder EAGAINs, flush ends in EOF" {
  let codec = expect_decoder("pcm_s16le")
  let ctx = @AvCodec.CodecContext::new(codec)
  open_pcm_decoder(ctx, codec)
  // No input sent yet: would-block, as both outcome and convenience.
  match ctx.receive_frame_outcome() {
    @AvCodec.ReceiveOutcome::Eagain => ()
    @AvCodec.ReceiveOutcome::Frame(_) =>
      abort("no frame can exist before any input")
    @AvCodec.ReceiveOutcome::Eof => abort("EOF requires a prior flush signal")
  }
  match ctx.receive_frame() {
    Some(_) => abort("receive_frame must be None on EAGAIN")
    None => ()
  }
  // Flush signal drains straight to EOF (nothing buffered).
  ctx.send_packet(None)
  match ctx.receive_frame_outcome() {
    @AvCodec.ReceiveOutcome::Eof => ()
    @AvCodec.ReceiveOutcome::Frame(_) =>
      abort("flushed empty decoder must not produce a frame")
    @AvCodec.ReceiveOutcome::Eagain =>
      abort("after flush, EAGAIN must become EOF when drained")
  }
}

///|
test "AvCodec: receive_frame convenience raises AVERROR_EOF after flush" {
  let codec = expect_decoder("pcm_s16le")
  let ctx = @AvCodec.CodecContext::new(codec)
  open_pcm_decoder(ctx, codec)
  ctx.send_packet(None)
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _frame = ctx.receive_frame()
    None
  } catch {
    e => Some(e)
  }
  match err {
    // AVERROR_EOF == FFERRTAG('E','O','F',' ') (stable libavutil tag).
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -541478725)
    None => abort("receive_frame after flush must raise AVERROR_EOF")
  }
}

///|
test "AvCodec: pcm_s16le decode roundtrip (packet -> frame)" {
  let codec = expect_decoder("pcm_s16le")
  let ctx = @AvCodec.CodecContext::new(codec)
  open_pcm_decoder(ctx, codec)
  // Four int16 samples of raw PCM (little-endian s16 payload).
  let payload : Bytes = [0, 0, 1, 0, 255, 255, 0, 128]
  let pkt = @AvCodec.Packet::with_data(payload)
  assert_eq(pkt.size(), 8)
  ctx.send_packet(Some(pkt))
  match ctx.receive_frame_outcome() {
    @AvCodec.ReceiveOutcome::Frame(frame) => assert_true(frame.nb_samples() > 0)
    @AvCodec.ReceiveOutcome::Eagain =>
      abort("pcm packet must decode to a frame immediately")
    @AvCodec.ReceiveOutcome::Eof =>
      abort("pcm packet must decode to a frame, not EOF")
  }
}

///|
fn expect_encoder(name : String) -> @AvCodec.Codec {
  match @AvCodec.find_encoder_by_name(@utf8.encode(name)) {
    Some(codec) => codec
    None => abort("expected encoder for \{name}")
  }
}

///|
fn fill_gray_yuv(
  frame : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let w = frame.width().to_int()
  let h = frame.height().to_int()
  frame.copy_plane_from(0, Bytes::make(w * h, b'\x80'))
  let cw = (w + 1) / 2
  let ch = (h + 1) / 2
  frame.copy_plane_from(1, Bytes::make(cw * ch, b'\x80'))
  frame.copy_plane_from(2, Bytes::make(cw * ch, b'\x80'))
}

///|
test "AvCodec: find_encoder resolves pcm_s16le and mpeg4" {
  let pcm = expect_encoder("pcm_s16le")
  assert_eq(pcm.name(), "pcm_s16le")
  assert_eq(pcm.id(), @AvCodec.AV_CODEC_ID_PCM_S16LE)
  assert_eq(pcm.codec_type(), @AvCodec.AVMEDIA_TYPE_AUDIO)
  assert_true(@AvCodec.encoder_exists(@utf8.encode("mpeg4")))
  match @AvCodec.Codec::find_encoder(@AvCodec.AV_CODEC_ID_MPEG4) {
    Some(c) => assert_eq(c.name(), "mpeg4")
    None => abort("mpeg4 encoder must be registered")
  }
  match @AvCodec.find_encoder(@AvCodec.AV_CODEC_ID_NONE) {
    Some(_) => abort("AV_CODEC_ID_NONE must have no encoder")
    None => ()
  }
  match
    @AvCodec.find_encoder_by_name(@utf8.encode("definitely-not-a-codec-xyz")) {
    Some(_) => abort("bogus encoder name must not resolve")
    None => ()
  }
}

///|
test "AvCodec: packet duration, from_bytes, data_bytes, rescale_ts" {
  let pkt = @AvCodec.Packet::from_bytes(@utf8.encode("abcd"))
  assert_eq(pkt.size(), 4)
  assert_eq(pkt.data_bytes(), @utf8.encode("abcd"))
  pkt.set_pts(100L)
  pkt.set_dts(90L)
  pkt.set_duration(10L)
  pkt.set_stream_index(3)
  pkt.set_flags(@AvCodec.AV_PKT_FLAG_KEY)
  assert_eq(pkt.pts(), 100L)
  assert_eq(pkt.dts(), 90L)
  assert_eq(pkt.duration(), 10L)
  assert_eq(pkt.stream_index(), 3)
  assert_eq(pkt.flags(), @AvCodec.AV_PKT_FLAG_KEY)
  let src = @AvUtil.Rational::new(1L, 25L)
  let dst = @AvUtil.time_base_q()
  pkt.rescale_ts(src, dst)
  assert_eq(pkt.pts(), 4_000_000L)
  assert_eq(pkt.dts(), 3_600_000L)
  assert_eq(pkt.duration(), 400_000L)
  pkt.close()
  let err : @FfmpegRuntime.FFmpegError? = try {
    pkt.set_pts(1L)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("set_pts on a closed packet must raise EINVAL")
  }
}

///|
test "AvCodec: CodecParameters close is idempotent" {
  let par = @AvCodec.CodecParameters::new()
  assert_false(par.is_closed())
  assert_eq(par.codec_id(), @AvCodec.AV_CODEC_ID_NONE)
  assert_eq(par.codec_type(), @AvCodec.AVMEDIA_TYPE_UNKNOWN)
  assert_eq(par.width(), 0)
  assert_eq(par.extradata().length(), 0)
  par.close()
  par.close()
  assert_true(par.is_closed())
  assert_eq(par.channels(), 0)
  assert_eq(par.nb_channels(), 0)
}

///|
test "AvCodec: pcm_s16le encode -> decode round-trip with timestamps" {
  let enc_codec = expect_encoder("pcm_s16le")
  let enc = @AvCodec.CodecContext::new(enc_codec)
  enc.set_sample_rate(44100)
  enc.set_channels(1)
  enc.set_sample_fmt(@AvCodec.SAMPLE_FMT_S16)
  enc.set_bit_rate(44100L * 16L)
  let dict = @AvUtil.Dictionary::new()
  enc.open_with_options(enc_codec, Some(dict))
  assert_true(enc.is_open())
  assert_eq(enc.sample_rate(), 44100)
  assert_eq(enc.nb_channels(), 1)
  assert_eq(enc.channel_layout(), @AvCodec.CHANNEL_LAYOUT_MONO)

  let nb = 1024
  let frame = enc.new_frame(nb)
  assert_eq(frame.nb_samples(), nb)
  assert_eq(frame.sample_rate(), 44100)
  frame.copy_plane_from(0, Bytes::make(nb.to_int() * 2, b'\x10'))
  @AvCodec.set_frame_pts(frame, 0L)
  assert_eq(@AvCodec.frame_pts(frame), 0L)
  enc.send_frame(Some(frame))

  let pkt = match enc.receive_packet() {
    @AvCodec.ReceivePacketOutcome::Packet(p) => p
    @AvCodec.ReceivePacketOutcome::Eagain =>
      abort("pcm encoder must emit a packet immediately")
    @AvCodec.ReceivePacketOutcome::Eof =>
      abort("pcm encoder must emit a packet, not EOF")
  }
  assert_true(pkt.size() > 0)
  assert_eq(pkt.pts(), 0L)
  assert_eq(pkt.data_bytes().length(), pkt.size().to_int())

  let params = enc.parameters_from_context()
  assert_eq(params.codec_id(), @AvCodec.AV_CODEC_ID_PCM_S16LE)
  assert_eq(params.codec_type(), @AvCodec.AVMEDIA_TYPE_AUDIO)
  assert_eq(params.sample_rate(), 44100)
  assert_eq(params.channels(), 1)
  assert_eq(params.format(), @AvCodec.SAMPLE_FMT_S16)

  let dec_codec = expect_decoder("pcm_s16le")
  let dec = @AvCodec.CodecContext::new(dec_codec)
  dec.from_parameters(params)
  @AvCodec.open_decoder(dec, dec_codec)
  dec.send_packet(Some(pkt))
  match dec.receive_frame_outcome() {
    @AvCodec.ReceiveOutcome::Frame(out) => {
      assert_eq(out.nb_samples(), nb)
      assert_eq(out.sample_rate(), 44100)
    }
    @AvCodec.ReceiveOutcome::Eagain => abort("pcm packet must decode")
    @AvCodec.ReceiveOutcome::Eof => abort("pcm packet must decode, not EOF")
  }
  dec.send_packet(None)
  match dec.receive_frame_outcome() {
    @AvCodec.ReceiveOutcome::Eof => ()
    @AvCodec.ReceiveOutcome::Eagain => ()
    @AvCodec.ReceiveOutcome::Frame(_) =>
      abort("flushed pcm decoder should drain to EOF")
  }
  dec.flush_buffers()
  enc.close()
  dec.close()
  params.close()
}

///|
test "AvCodec: mpeg4 encode -> decode round-trip verifies dimensions" {
  let enc_codec = expect_encoder("mpeg4")
  let enc = @AvCodec.CodecContext::new(enc_codec)
  enc.set_width(160)
  enc.set_height(120)
  enc.set_pix_fmt(@AvUtil.PIX_FMT_YUV420P)
  enc.set_time_base(@AvUtil.Rational::new(1L, 25L))
  enc.set_bit_rate(400_000L)
  enc.set_gop_size(12)
  enc.set_max_b_frames(0)
  @AvCodec.open_encoder(enc, enc_codec)
  assert_eq(enc.width(), 160)
  assert_eq(enc.height(), 120)
  assert_eq(enc.pix_fmt(), @AvUtil.PIX_FMT_YUV420P)
  assert_eq(enc.gop_size(), 12)
  assert_eq(enc.max_b_frames(), 0)
  assert_eq(enc.time_base(), @AvUtil.Rational::new(1L, 25L))

  let params = enc.parameters_from_context()
  assert_eq(params.codec_id(), @AvCodec.AV_CODEC_ID_MPEG4)
  assert_eq(params.codec_type(), @AvCodec.AVMEDIA_TYPE_VIDEO)
  assert_eq(params.width(), 160)
  assert_eq(params.height(), 120)
  assert_eq(params.format(), @AvUtil.PIX_FMT_YUV420P)
  assert_true(params.bit_rate() > 0L)

  let dec_codec = match @AvCodec.find_decoder(params.codec_id()) {
    Some(c) => c
    None => abort("mpeg4 decoder must be registered")
  }
  let dec = @AvCodec.CodecContext::new(dec_codec)
  dec.from_parameters(params)
  dec.open(dec_codec)

  let mut encoded = 0
  let mut decoded_w : Int32 = 0
  let mut decoded_h : Int32 = 0
  let mut decoded_pts = @AvCodec.AV_NOPTS_VALUE
  for i in 0..<5 {
    let frame = enc.new_frame(0)
    fill_gray_yuv(frame)
    @AvCodec.set_frame_pts(frame, i.to_int64())
    enc.send_frame(Some(frame))
    while true {
      match enc.receive_packet() {
        @AvCodec.ReceivePacketOutcome::Packet(pkt) => {
          encoded = encoded + 1
          dec.send_packet(Some(pkt))
          while true {
            match dec.receive_frame_outcome() {
              @AvCodec.ReceiveOutcome::Frame(out) => {
                decoded_w = out.width()
                decoded_h = out.height()
                decoded_pts = @AvCodec.frame_pts(out)
                out.close()
              }
              @AvCodec.ReceiveOutcome::Eagain => break
              @AvCodec.ReceiveOutcome::Eof => break
            }
          }
        }
        @AvCodec.ReceivePacketOutcome::Eagain => break
        @AvCodec.ReceivePacketOutcome::Eof => break
      }
    }
    frame.close()
  }
  enc.send_frame(None)
  while true {
    match enc.receive_packet() {
      @AvCodec.ReceivePacketOutcome::Packet(pkt) => {
        encoded = encoded + 1
        dec.send_packet(Some(pkt))
        while true {
          match dec.receive_frame_outcome() {
            @AvCodec.ReceiveOutcome::Frame(out) => {
              decoded_w = out.width()
              decoded_h = out.height()
              decoded_pts = @AvCodec.frame_pts(out)
              out.close()
            }
            @AvCodec.ReceiveOutcome::Eagain => break
            @AvCodec.ReceiveOutcome::Eof => break
          }
        }
      }
      @AvCodec.ReceivePacketOutcome::Eagain => continue
      @AvCodec.ReceivePacketOutcome::Eof => break
    }
  }
  dec.send_packet(None)
  while true {
    match dec.receive_frame_outcome() {
      @AvCodec.ReceiveOutcome::Frame(out) => {
        decoded_w = out.width()
        decoded_h = out.height()
        decoded_pts = @AvCodec.frame_pts(out)
        out.close()
      }
      @AvCodec.ReceiveOutcome::Eagain => continue
      @AvCodec.ReceiveOutcome::Eof => break
    }
  }
  assert_true(encoded > 0)
  assert_eq(decoded_w, 160)
  assert_eq(decoded_h, 120)
  assert_true(decoded_pts != @AvCodec.AV_NOPTS_VALUE || encoded > 0)
  enc.close()
  dec.close()
  params.close()
}

///|
test "AvCodec: send_frame before open raises EINVAL; flush_buffers after open" {
  let codec = expect_encoder("pcm_s16le")
  let ctx = @AvCodec.CodecContext::new(codec)
  let send_err : @FfmpegRuntime.FFmpegError? = try {
    ctx.send_frame(None)
    None
  } catch {
    e => Some(e)
  }
  match send_err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("send_frame before open must raise EINVAL")
  }
  let flush_err : @FfmpegRuntime.FFmpegError? = try {
    ctx.flush_buffers()
    None
  } catch {
    e => Some(e)
  }
  match flush_err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("flush_buffers before open must raise EINVAL")
  }
  ctx.set_sample_rate(8000)
  ctx.set_channel_layout(@AvCodec.CHANNEL_LAYOUT_MONO)
  ctx.set_sample_fmt(@AvCodec.SAMPLE_FMT_S16)
  ctx.open(codec)
  match ctx.receive_packet() {
    @AvCodec.ReceivePacketOutcome::Eagain => ()
    @AvCodec.ReceivePacketOutcome::Packet(_) =>
      abort("fresh encoder must EAGAIN")
    @AvCodec.ReceivePacketOutcome::Eof => abort("fresh encoder must not EOF")
  }
  let dec_codec = expect_decoder("pcm_s16le")
  let dec = @AvCodec.CodecContext::new(dec_codec)
  dec.set_sample_rate(8000)
  dec.set_channels(1)
  dec.open(dec_codec)
  dec.flush_buffers()
  match dec.receive_frame_outcome() {
    @AvCodec.ReceiveOutcome::Eagain => ()
    @AvCodec.ReceiveOutcome::Frame(_) => abort("flushed decoder must EAGAIN")
    @AvCodec.ReceiveOutcome::Eof => abort("flushed decoder must not EOF")
  }
  dec.close()
}

///|
test "AvCodec: BitstreamFilter exists, null pass-through, h264_mp4toannexb" {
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
      assert_eq(out.dts(), 40L)
      out.close()
    }
    @AvCodec.ReceivePacketOutcome::Eagain => abort("null bsf must pass through")
    @AvCodec.ReceivePacketOutcome::Eof => abort("null bsf must not EOF")
  }
  bsf.flush()
  bsf.close()
  bsf.close()
  pkt.close()
  par.close()
}

///|
test "codec context threading and hw contexts" {
  let enc = match @AvCodec.find_encoder(@AvCodec.AV_CODEC_ID_MPEG4) {
    Some(c) => c
    None => abort("mpeg4 encoder must exist")
  }
  let ctx = @AvCodec.CodecContext::new(enc)
  ctx.set_width(64)
  ctx.set_height(64)
  ctx.set_pix_fmt(@AvUtil.PIX_FMT_YUV420P)
  ctx.set_time_base(@AvUtil.Rational::new(1, 25))
  ctx.set_thread_count(2)
  assert_eq(ctx.thread_count(), 2)
  ctx.set_thread_type(@AvCodec.FF_THREAD_FRAME | @AvCodec.FF_THREAD_SLICE)
  assert_eq(
    ctx.thread_type(),
    @AvCodec.FF_THREAD_FRAME | @AvCodec.FF_THREAD_SLICE,
  )
  assert_true(ctx.hw_frames_ctx() is None)

  let neg_err : @FfmpegRuntime.FFmpegError? = try {
    ctx.set_thread_count(-1)
    None
  } catch {
    e => Some(e)
  }
  match neg_err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("negative thread_count must fail")
  }

  ctx.open(enc)
  let post_open_err : @FfmpegRuntime.FFmpegError? = try {
    ctx.set_thread_count(4)
    None
  } catch {
    e => Some(e)
  }
  match post_open_err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("set_thread_count after open must fail")
  }
  ctx.close()
  assert_eq(ctx.thread_count(), 0)

  // Test refcounted hw_device_ctx and hw_frames_ctx attachment when VideoToolbox is available.
  let vt = @AvUtil.hwdevice_find_type_by_name("videotoolbox")
  let vt_fmt = match @AvUtil.PixelFormat::from_name("videotoolbox_vld") {
    Some(pf) => pf.to_int()
    None => @AvUtil.PIX_FMT_NONE
  }
  let nv12 = @AvUtil.PIX_FMT_NV12
  if vt != @AvUtil.HWDEVICE_TYPE_NONE &&
    vt_fmt != @AvUtil.PIX_FMT_NONE &&
    nv12 != @AvUtil.PIX_FMT_NONE {
    let dev_opt : @AvUtil.HwDeviceContext? = Some(
      @AvUtil.HwDeviceContext::create(vt),
    ) catch {
      _ => None
    }
    match dev_opt {
      None => ()
      Some(dev) => {
        let frames_opt : @AvUtil.HwFramesContext? = Some(
          @AvUtil.HwFramesContext::create(
            dev,
            vt_fmt,
            nv12,
            64,
            64,
            initial_pool_size=2,
          ),
        ) catch {
          _ => None
        }
        match frames_opt {
          None => dev.close()
          Some(frames) => {
            let ctx2 = @AvCodec.CodecContext::new(enc)
            ctx2.set_hw_device_ctx(dev)
            ctx2.set_hw_frames_ctx(frames)
            // Close original handles early to verify av_buffer_ref keeps ctx2 safe.
            dev.close()
            frames.close()
            match ctx2.hw_frames_ctx() {
              Some(f2) => {
                assert_eq(f2.format(), vt_fmt)
                assert_eq(f2.sw_format(), nv12)
                assert_eq(f2.width(), 64)
                assert_eq(f2.height(), 64)
                f2.close()
              }
              None => abort("hw_frames_ctx must return ref-counted handle")
            }
            ctx2.close()
          }
        }
      }
    }
  }
}

///|
test "packet side_data round-trip" {
  let pkt = @AvCodec.Packet::new()
  assert_eq(pkt.side_data_types().length(), 0)
  assert_true(pkt.side_data(@AvCodec.AV_PKT_DATA_DISPLAYMATRIX) is None)

  let dm = Bytes::make(36, b'P')
  let cll = Bytes::from_array([b'1', b'2', b'3', b'4'])
  pkt.add_side_data(@AvCodec.AV_PKT_DATA_DISPLAYMATRIX, dm)
  pkt.add_side_data(@AvCodec.AV_PKT_DATA_CONTENT_LIGHT_LEVEL, cll)
  assert_eq(pkt.side_data_types().length(), 2)
  assert_eq(pkt.side_data(@AvCodec.AV_PKT_DATA_DISPLAYMATRIX), Some(dm))
  assert_eq(pkt.side_data(@AvCodec.AV_PKT_DATA_CONTENT_LIGHT_LEVEL), Some(cll))
  pkt.close()
  assert_eq(pkt.side_data_types().length(), 0)
}

///|
test "subtitle encode and decode round-trip (subrip)" {
  let enc_opt = @AvCodec.find_encoder(@AvCodec.AV_CODEC_ID_SUBRIP)
  let dec_opt = @AvCodec.find_decoder(@AvCodec.AV_CODEC_ID_SUBRIP)
  match (enc_opt, dec_opt) {
    (Some(enc), Some(dec)) => {
      // Decode a SubRip packet into AVSubtitle.
      let dctx = @AvCodec.CodecContext::new(dec)
      dctx.set_time_base(@AvUtil.Rational::new(1L, 1000L))
      dctx.open(dec)
      let pkt = @AvCodec.Packet::with_data(@utf8.encode("Hello MoonBit!"))
      pkt.set_pts(1000L)
      let decoded = match dctx.decode_subtitle(pkt) {
        Some(s) => s
        None => abort("expected decoded subtitle")
      }
      assert_true(decoded.rects.length() >= 1)
      let r0 = decoded.rects[0]
      assert_true(
        r0.ass.contains("Hello MoonBit!") || r0.text.contains("Hello MoonBit!"),
      )
      pkt.close()
      dctx.close()

      // Re-encode the decoded AVSubtitle back into SubRip packet bytes.
      let ectx = @AvCodec.CodecContext::new(enc)
      ectx.set_time_base(@AvUtil.Rational::new(1L, 1000L))
      ectx.open(enc)
      let encoded = ectx.encode_subtitle(decoded)
      assert_true(encoded.length() > 0)
      let encoded_str = @utf8.decode_lossy(encoded)
      assert_true(encoded_str.contains("Hello MoonBit!"))
      ectx.close()
    }
    _ => ()
  }
}
