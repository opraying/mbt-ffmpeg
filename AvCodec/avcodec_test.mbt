// port-status: smoke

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
