// port-status: accepted

///|
#borrow(path, errbuf)
extern "C" fn mbt_avformat_slurp_path(
  path : Bytes,
  errbuf : FixedArray[Int32],
) -> Bytes = "mbt_avformat_slurp_path"

///|
fn tone_path() -> Bytes {
  @utf8.encode("AvFormat/testdata/tone.wav")
}

///|
fn slurp_path(path : Bytes) -> Bytes raise @FfmpegRuntime.FFmpegError {
  let errbuf : FixedArray[Int32] = FixedArray::make(1, 0)
  let data = mbt_avformat_slurp_path(path, errbuf)
  if errbuf[0] < 0 {
    let code = errbuf[0]
    let code = if code == 0 { -2 } else { code }
    raise @FfmpegRuntime.FFmpegError(
      code~,
      message=@FfmpegRuntime.error_message(code),
    )
  }
  data
}

///|
fn open_tone() -> @AvFormat.FormatContext raise @FfmpegRuntime.FFmpegError {
  @AvFormat.open_input(tone_path())
}

///|
test "AvFormat: version is linked and sane" {
  assert_true(@AvFormat.version_major() >= 58U)
  assert_true(@AvFormat.version_major() != 0U)
  assert_false(@AvFormat.error_message(-2).is_empty())
}

///|
test "AvFormat: open_input raises FFmpegError for a missing file" {
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ctx = @AvFormat.open_input(
      @utf8.encode("/nonexistent/mbt-ffmpeg-probe-missing.wav"),
    )
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, message~)) => {
      assert_true(code < 0)
      assert_false(message.is_empty())
    }
    None => abort("open_input on a missing file must raise")
  }
}

///|
test "AvFormat: open_input rejects interior-NUL paths" {
  let path : Bytes = [97, 0, 98]
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ctx = @AvFormat.open_input(path)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("interior-NUL path must raise EINVAL")
  }
}

///|
// Hermetic fixture: `AvFormat/testdata/tone.wav` is a ~9KB
// ffmpeg-CLI-generated 0.1s sine tone (`-c:a pcm_s16le`, mono
// 44100 Hz), committed so tests never need the ffmpeg CLI or network
// media. The path is relative to the module root, which is the
// `moon test` cwd (determined empirically: a package-relative
// `testdata/tone.wav` path fails with ENOENT under `moon test`).
test "AvFormat: stream enrichment APIs read the WAV fixture" {
  let ctx = open_tone()
  assert_eq(ctx.stream_count(), 1)
  assert_eq(ctx.format_name(), Some("wav"))
  assert_eq(ctx.stream_codec_name(0), Some("pcm_s16le"))
  assert_eq(ctx.stream_media_type(0), Some(@AvFormat.AVMEDIA_TYPE_AUDIO))
  match ctx.stream_codec_id(0) {
    Some(id) => assert_true(id > 0)
    None => abort("stream 0 of the WAV fixture must have a codec id")
  }
  match ctx.stream_time_base(0) {
    Some(tb) => {
      assert_true(tb.is_valid())
      assert_true(tb.den > 0L)
    }
    None => abort("WAV stream 0 must have a time_base")
  }
  match ctx.stream_avg_frame_rate(0) {
    Some(r) => assert_true(r.den != 0L)
    None => ()
  }
  ignore(ctx.stream_nb_frames(0))
  ignore(ctx.stream_metadata_get(0, "encoder"))
  let meta = ctx.stream_metadata(0)
  assert_true(meta.count() >= 0)
  meta.close()
  assert_eq(ctx.find_best_stream(@AvFormat.AVMEDIA_TYPE_AUDIO), Some(0))
  assert_eq(ctx.find_best_stream(@AvFormat.AVMEDIA_TYPE_VIDEO), None)
  assert_eq(ctx.stream_codec_id(1), None)
  assert_eq(ctx.stream_codec_id(-1), None)
  assert_eq(ctx.stream_media_type(1), None)
  assert_eq(ctx.stream_media_type(-1), None)
  assert_eq(ctx.stream_time_base(1), None)
  assert_eq(ctx.stream_nb_frames(-1), None)
  ctx.close()
}

///|
test "AvFormat: open_input_bytes demuxes the WAV fixture" {
  let bytes = slurp_path(tone_path())
  assert_true(bytes.length() > 0)
  let ctx = @AvFormat.open_input_bytes(bytes)
  assert_eq(ctx.stream_count(), 1)
  assert_eq(ctx.stream_codec_name(0), Some("pcm_s16le"))
  assert_eq(ctx.stream_media_type(0), Some(@AvFormat.AVMEDIA_TYPE_AUDIO))
  assert_eq(ctx.find_best_stream(@AvFormat.AVMEDIA_TYPE_AUDIO), Some(0))
  let mut count = 0
  let mut saw_eof = false
  while !saw_eof {
    match ctx.read_packet() {
      Some(pkt) => {
        assert_eq(pkt.stream_index(), 0)
        count += 1
        pkt.close()
      }
      None => saw_eof = true
    }
  }
  assert_true(count >= 1)
  ctx.close()
}

///|
test "AvFormat: open_input_bytes with format_hint=wav" {
  let bytes = slurp_path(tone_path())
  let ctx = @AvFormat.open_input_bytes(bytes, format_hint="wav")
  assert_eq(ctx.format_name(), Some("wav"))
  assert_eq(ctx.stream_count(), 1)
  ctx.close()
}

///|
test "AvFormat: open_input_bytes rejects empty buffers" {
  let empty : Bytes = Bytes::make(0, b'\x00')
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_input_bytes(empty)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("empty buffer must raise EINVAL")
  }
}

///|
test "AvFormat: read_packet demuxes the WAV fixture until EOF" {
  let ctx = open_tone()
  let mut count = 0
  let mut saw_eof = false
  while !saw_eof {
    match ctx.read_packet() {
      Some(pkt) => {
        assert_eq(pkt.stream_index(), 0)
        count += 1
        pkt.close()
      }
      None => saw_eof = true
    }
  }
  assert_true(count >= 1)
  // EOF is sticky in practice for a plain file: reading past it keeps
  // returning None rather than raising.
  assert_true(ctx.read_packet() is None)
  ctx.close()
}

///|
test "AvFormat: seek_frame rewinds the WAV fixture" {
  let ctx = open_tone()
  match ctx.read_packet() {
    Some(pkt) => pkt.close()
    None => abort("expected at least one packet before seek")
  }
  ctx.seek_frame(0, 0L, @AvFormat.AVSEEK_FLAG_BACKWARD)
  match ctx.read_packet() {
    Some(pkt) => {
      assert_eq(pkt.stream_index(), 0)
      pkt.close()
    }
    None => abort("expected a packet after seek_frame to 0")
  }
  ctx.close()
}

///|
test "AvFormat: seek_frame on a closed context raises EINVAL" {
  let ctx = open_tone()
  ctx.close()
  let err : @FfmpegRuntime.FFmpegError? = try {
    ctx.seek_frame(0, 0L, 0)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("seek_frame after close must raise")
  }
}

///|
test "AvFormat: mux WAV to memory and demux the result" {
  let src = open_tone()
  let codec_id = match src.stream_codec_id(0) {
    Some(id) => id
    None => abort("fixture stream 0 has no codec id")
  }
  let dst = @AvFormat.open_output_bytes("wav")
  assert_eq(dst.format_name(), Some("wav"))
  let out_idx = dst.add_stream(codec_id)
  assert_eq(out_idx, 0)
  assert_eq(dst.stream_count(), 1)
  dst.copy_parameters_from(out_idx, src, 0)
  dst.write_header()
  let mut packets = 0
  let mut done = false
  while !done {
    match src.read_packet() {
      Some(pkt) => {
        dst.write_packet(pkt)
        packets += 1
        pkt.close()
      }
      None => done = true
    }
  }
  assert_true(packets >= 1)
  dst.write_trailer()
  let muxed = dst.finalize()
  assert_true(muxed.length() > 0)
  src.close()
  let round = @AvFormat.open_input_bytes(muxed, format_hint="wav")
  assert_eq(round.stream_count(), 1)
  assert_eq(round.stream_codec_name(0), Some("pcm_s16le"))
  assert_eq(round.find_best_stream(@AvFormat.AVMEDIA_TYPE_AUDIO), Some(0))
  let mut back = 0
  let mut eof = false
  while !eof {
    match round.read_packet() {
      Some(pkt) => {
        back += 1
        pkt.close()
      }
      None => eof = true
    }
  }
  assert_true(back >= 1)
  round.close()
}

///|
test "AvFormat: interleaved_write_frame mux round-trip" {
  let src = open_tone()
  let codec_id = match src.stream_codec_id(0) {
    Some(id) => id
    None => abort("fixture stream 0 has no codec id")
  }
  let dst = @AvFormat.open_output_bytes("wav")
  let idx = dst.add_stream(codec_id)
  dst.copy_parameters_from(idx, src, 0)
  match src.stream_time_base(0) {
    Some(tb) => dst.set_stream_time_base(idx, tb)
    None => ()
  }
  dst.write_header()
  let mut n = 0
  let mut done = false
  while !done {
    match src.read_packet() {
      Some(pkt) => {
        dst.interleaved_write_frame(pkt)
        n += 1
        pkt.close()
      }
      None => done = true
    }
  }
  assert_true(n >= 1)
  let muxed = dst.finalize()
  src.close()
  let round = @AvFormat.open_input_bytes(muxed)
  assert_eq(round.stream_codec_name(0), Some("pcm_s16le"))
  round.close()
}

///|
test "AvFormat: open_output_bytes close is idempotent" {
  let dst = @AvFormat.open_output_bytes("wav")
  dst.close()
  dst.close()
  assert_eq(dst.stream_count(), 0)
}

///|
test "AvFormat: open_output_path rejects interior-NUL paths" {
  let path : Bytes = [97, 0, 98]
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.open_output_path(path)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("interior-NUL output path must raise EINVAL")
  }
}

///|
test "AvFormat: add_stream after close raises EINVAL" {
  let dst = @AvFormat.open_output_bytes("wav")
  dst.close()
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = dst.add_stream(65536)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("add_stream after close must raise")
  }
}

///|
/// Coordinator integration test: demux (AvFormat) -> decode (AvCodec)
/// -> frames (AvUtil), the full read path in one loop. The fixture is
/// 0.1s of 440 Hz sine, pcm_s16le, mono 44100 Hz; sample rate/channels
/// are set explicitly because CodecParameters-from-stream is deferred
/// (see AvCodec milestone notes) — PCM refuses to open at rate 0.
test "AvFormat+AvCodec: decode tone.wav fixture end to end" {
  let ctx = @AvFormat.open_input(@utf8.encode("AvFormat/testdata/tone.wav")) catch {
    e => abort("open_input failed: \{e}")
  }
  let sid = match ctx.find_best_stream(@AvFormat.AVMEDIA_TYPE_AUDIO) {
    Some(i) => i
    None => abort("no audio stream in fixture")
  }
  let codec_id = match ctx.stream_codec_id(sid) {
    Some(id) => id
    None => abort("audio stream has no codec id")
  }
  let codec = match @AvCodec.find_decoder(codec_id) {
    Some(c) => c
    None => abort("no decoder for fixture codec id \{codec_id}")
  }
  let dec = @AvCodec.CodecContext::new(codec) catch {
    e => abort("avcodec_alloc_context3 failed: \{e}")
  }
  ignore(dec.set_sample_rate(44100))
  ignore(dec.set_channels(1))
  dec.open(codec) catch {
    e => abort("avcodec_open2 failed: \{e}")
  }
  let mut frames = 0
  let mut samples = 0
  let mut done = false
  while !done {
    match ctx.read_packet() {
      Some(pkt) =>
        if pkt.stream_index() == sid {
          @AvCodec.send_packet(dec, Some(pkt)) catch {
            e => abort("send_packet failed: \{e}")
          }
          let mut draining = true
          while draining {
            let outcome = dec.receive_frame_outcome() catch {
              e => abort("receive_frame failed: \{e}")
            }
            match outcome {
              @AvCodec.ReceiveOutcome::Frame(frame) => {
                frames = frames + 1
                samples = samples + frame.nb_samples()
                frame.close()
              }
              @AvCodec.ReceiveOutcome::Eagain => draining = false
              @AvCodec.ReceiveOutcome::Eof =>
                abort("unexpected EOF before flush")
            }
          }
        }
      None => done = true
    }
  }
  // Flush: EOF arrives as a value from receive_frame_outcome.
  @AvCodec.send_packet(dec, None) catch {
    e => abort("flush send_packet failed: \{e}")
  }
  let mut flushing = true
  while flushing {
    let outcome = dec.receive_frame_outcome() catch {
      e => abort("flush receive_frame failed: \{e}")
    }
    match outcome {
      @AvCodec.ReceiveOutcome::Frame(frame) => {
        frames = frames + 1
        samples = samples + frame.nb_samples()
        frame.close()
      }
      @AvCodec.ReceiveOutcome::Eagain =>
        abort("EAGAIN after flush (decoder stuck)")
      @AvCodec.ReceiveOutcome::Eof => flushing = false
    }
  }
  assert_true(frames > 0)
  assert_true(samples > 0)
  dec.close()
  ctx.close()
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
fn open_mpeg4_encoder() -> @AvCodec.CodecContext raise @FfmpegRuntime.FFmpegError {
  let enc_codec = match @AvCodec.find_encoder(@AvCodec.AV_CODEC_ID_MPEG4) {
    Some(c) => c
    None => abort("mpeg4 encoder must be registered")
  }
  let enc = @AvCodec.CodecContext::new(enc_codec)
  enc.set_width(160)
  enc.set_height(120)
  enc.set_pix_fmt(@AvUtil.PIX_FMT_YUV420P)
  enc.set_time_base(@AvUtil.Rational::new(1L, 25L))
  enc.set_bit_rate(400_000L)
  enc.set_gop_size(12)
  enc.set_max_b_frames(0)
  @AvCodec.open_encoder(enc, enc_codec)
  enc
}

///|
fn drain_mpeg4_to_mux(
  enc : @AvCodec.CodecContext,
  mux : @AvFormat.FormatOutputContext,
  idx : Int32,
  src_tb : @AvUtil.Rational,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  let dst_tb = match mux.stream_time_base(idx) {
    Some(t) => t
    None => src_tb
  }
  let mut n = 0
  while true {
    match enc.receive_packet() {
      @AvCodec.ReceivePacketOutcome::Packet(pkt) => {
        pkt.rescale_ts(src_tb, dst_tb)
        pkt.set_stream_index(idx)
        mux.write_packet(pkt)
        n = n + 1
        pkt.close()
      }
      @AvCodec.ReceivePacketOutcome::Eagain => break
      @AvCodec.ReceivePacketOutcome::Eof => break
    }
  }
  n
}

///|
fn mux_synthetic_mpeg4(format_name : String, copy_from_ctx : Bool) -> Bytes {
  try {
    let enc = open_mpeg4_encoder()
    let src_tb = enc.time_base()
    let mux = @AvFormat.open_output_bytes(format_name)
    let idx = mux.add_stream(@AvCodec.AV_CODEC_ID_MPEG4)
    mux.set_stream_video(
      idx,
      @AvCodec.AV_CODEC_ID_MPEG4,
      160,
      120,
      @AvUtil.PIX_FMT_YUV420P,
      1,
      25,
      bit_rate=400_000L,
    )
    if mux.stream_width(idx) != Some(160) || mux.stream_height(idx) != Some(120) {
      abort("set_stream_video did not store 160x120 on \{format_name}")
    }
    if copy_from_ctx {
      mux.copy_stream_parameters_from_context(idx, enc)
    } else {
      let par = enc.parameters_from_context()
      mux.set_stream_extradata(idx, par.extradata())
      mux.copy_codec_parameters(idx, par)
      par.close()
    }
    mux.write_header()
    let mut encoded = 0
    for i in 0..<4 {
      let frame = enc.new_frame(0)
      fill_gray_yuv(frame)
      @AvCodec.set_frame_pts(frame, i.to_int64())
      enc.send_frame(Some(frame))
      encoded = encoded + drain_mpeg4_to_mux(enc, mux, idx, src_tb)
      frame.close()
    }
    enc.send_frame(None)
    encoded = encoded + drain_mpeg4_to_mux(enc, mux, idx, src_tb)
    if encoded < 1 {
      abort("\{format_name} mux produced no packets")
    }
    mux.write_trailer()
    let muxed = mux.finalize()
    enc.close()
    muxed
  } catch {
    e => abort("\{format_name} mux failed: \{e}")
  }
}

///|
fn assert_mpeg4_roundtrip(format_name : String, muxed : Bytes) -> Unit {
  if muxed.length() <= 0 {
    abort("\{format_name} muxed buffer is empty")
  }
  let round = @AvFormat.open_input_bytes(muxed) catch {
    e => abort("\{format_name} open_input_bytes failed: \{e}")
  }
  if round.stream_count() != 1 {
    abort("\{format_name} expected 1 stream, got \{round.stream_count()}")
  }
  if round.stream_media_type(0) != Some(@AvFormat.AVMEDIA_TYPE_VIDEO) {
    abort("\{format_name} expected video stream")
  }
  if round.stream_codec_id(0) != Some(@AvCodec.AV_CODEC_ID_MPEG4) {
    abort("\{format_name} expected mpeg4 codec id")
  }
  if round.stream_width(0) != Some(160) {
    abort("\{format_name} expected width 160")
  }
  if round.stream_height(0) != Some(120) {
    abort("\{format_name} expected height 120")
  }
  match round.stream_codec_name(0) {
    Some(name) =>
      if name != "mpeg4" {
        abort("\{format_name} expected codec name mpeg4, got \{name}")
      }
    None => abort("\{format_name} round-trip must report mpeg4")
  }
  let mut packets = 0
  let mut eof = false
  while !eof {
    let pkt = round.read_packet() catch {
      e => abort("\{format_name} read_packet failed: \{e}")
    }
    match pkt {
      Some(pkt) => {
        if pkt.stream_index() != 0 {
          abort("\{format_name} packet stream_index != 0")
        }
        if pkt.size() <= 0 {
          abort("\{format_name} empty packet")
        }
        packets = packets + 1
        pkt.close()
      }
      None => eof = true
    }
  }
  if packets < 1 {
    abort("\{format_name} demuxed no packets")
  }
  round.close()
}

///|
test "AvFormat: set_stream_video validation" {
  let dst = @AvFormat.open_output_bytes("avi")
  let idx = dst.add_stream(@AvCodec.AV_CODEC_ID_MPEG4)
  let err_w : @FfmpegRuntime.FFmpegError? = try {
    dst.set_stream_video(idx, @AvCodec.AV_CODEC_ID_MPEG4, 0, 120, 0, 1, 25)
    None
  } catch {
    e => Some(e)
  }
  match err_w {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("width <= 0 must raise EINVAL")
  }
  let err_tb : @FfmpegRuntime.FFmpegError? = try {
    dst.set_stream_video(idx, @AvCodec.AV_CODEC_ID_MPEG4, 160, 120, 0, 1, 0)
    None
  } catch {
    e => Some(e)
  }
  match err_tb {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("time_base_den <= 0 must raise EINVAL")
  }
  let err_idx : @FfmpegRuntime.FFmpegError? = try {
    dst.set_stream_video(3, @AvCodec.AV_CODEC_ID_MPEG4, 160, 120, 0, 1, 25)
    None
  } catch {
    e => Some(e)
  }
  match err_idx {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("out-of-range stream index must raise EINVAL")
  }
  dst.set_stream_video(
    idx,
    @AvCodec.AV_CODEC_ID_MPEG4,
    160,
    120,
    @AvUtil.PIX_FMT_YUV420P,
    1,
    25,
    bit_rate=400_000L,
  )
  assert_eq(dst.stream_width(idx), Some(160))
  assert_eq(dst.stream_height(idx), Some(120))
  dst.close()
  let err_closed : @FfmpegRuntime.FFmpegError? = try {
    dst.set_stream_video(0, @AvCodec.AV_CODEC_ID_MPEG4, 160, 120, 0, 1, 25)
    None
  } catch {
    e => Some(e)
  }
  match err_closed {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("set_stream_video after close must raise EINVAL")
  }
}

///|
test "AvFormat: in-memory Matroska MPEG-4 mux/demux round-trip" {
  let muxed = mux_synthetic_mpeg4("matroska", true)
  assert_mpeg4_roundtrip("matroska", muxed)
}

///|
test "AvFormat: in-memory MP4 MPEG-4 mux/demux via set_stream_video" {
  let muxed = mux_synthetic_mpeg4("mp4", false)
  assert_mpeg4_roundtrip("mp4", muxed)
}

///|
#borrow(path)
extern "C" fn mbt_avformat_unlink(path : Bytes) -> Int32 = "mbt_avformat_unlink"

///|
#borrow(path)
extern "C" fn mbt_avformat_mkdir(path : Bytes) -> Int32 = "mbt_avformat_mkdir"

///|
fn unlink_path(path : String) -> Unit {
  ignore(mbt_avformat_unlink(@utf8.encode(path)))
}

///|
fn ensure_dir(path : String) -> Unit {
  ignore(mbt_avformat_mkdir(@utf8.encode(path)))
}

///|
test "AvFormat: open_path file round-trip and set_timeout_ms" {
  let path = "scratchpad/avformat-path-roundtrip.wav"
  ensure_dir("scratchpad")
  unlink_path(path)
  let src = open_tone()
  let codec_id = match src.stream_codec_id(0) {
    Some(id) => id
    None => abort("fixture stream 0 has no codec id")
  }
  src.set_timeout_ms(5_000L)
  let dst = @AvFormat.OutputContext::open_path(path, format_name="wav")
  let idx = dst.add_stream(codec_id)
  dst.copy_parameters_from(idx, src, 0)
  dst.write_header()
  let mut packets = 0
  let mut done = false
  while !done {
    match src.read_packet() {
      Some(pkt) => {
        dst.write_packet(pkt)
        packets += 1
        pkt.close()
      }
      None => done = true
    }
  }
  assert_true(packets >= 1)
  dst.write_trailer()
  dst.close()
  src.close()

  let round = @AvFormat.InputContext::open_path(path)
  round.set_timeout_ms(2_000L)
  assert_eq(round.stream_count(), 1)
  assert_eq(round.stream_codec_name(0), Some("pcm_s16le"))
  let mut back = 0
  let mut eof = false
  while !eof {
    match round.read_packet() {
      Some(pkt) => {
        back += 1
        pkt.close()
      }
      None => eof = true
    }
  }
  assert_true(back >= 1)
  let closed_err : @FfmpegRuntime.FFmpegError? = try {
    round.set_timeout_ms(-1L)
    None
  } catch {
    e => Some(e)
  }
  match closed_err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("negative timeout must raise EINVAL")
  }
  round.close()
  let after_close : @FfmpegRuntime.FFmpegError? = try {
    round.set_timeout_ms(10L)
    None
  } catch {
    e => Some(e)
  }
  match after_close {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("set_timeout_ms after close must raise EINVAL")
  }
  unlink_path(path)
}

///|
test "AvFormat: open_path missing file raises FFmpegError" {
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @AvFormat.InputContext::open_path(
      "scratchpad/mbt-ffmpeg-missing-path-roundtrip.wav",
    )
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, message~)) => {
      assert_true(code < 0)
      assert_false(message.is_empty())
    }
    None => abort("open_path on a missing file must raise")
  }
}

///|
test "AvFormat: Matroska chapters round-trip" {
  let out = @AvFormat.open_output_bytes("matroska")
  let st = out.add_stream(@AvCodec.AV_CODEC_ID_PCM_S16LE)
  out.set_stream_audio(st, 44100, 1)
  out.add_chapter(
    1L,
    @AvUtil.Rational::new(1L, 1000L),
    0L,
    5000L,
    title="Intro",
  )
  out.add_chapter(
    2L,
    @AvUtil.Rational::new(1L, 1000L),
    5000L,
    10000L,
    title="Main",
  )
  out.write_header()
  let pkt = @AvCodec.Packet::with_data(Bytes::make(1024, b''))
  pkt.set_stream_index(st)
  pkt.set_pts(0L)
  pkt.set_dts(0L)
  out.write_packet(pkt)
  pkt.close()
  let muxed = out.finalize()
  assert_true(muxed.length() > 0)

  let inp = @AvFormat.open_input_bytes(muxed, format_hint="matroska")
  let chs = inp.chapters()
  assert_eq(chs.length(), 2)
  let mut found_intro = false
  let mut found_main = false
  for ch in chs {
    for kv in ch.metadata {
      if kv.0 == "title" && kv.1 == "Intro" {
        found_intro = true
      }
      if kv.0 == "title" && kv.1 == "Main" {
        found_main = true
      }
    }
  }
  assert_true(found_intro)
  assert_true(found_main)
  inp.close()
}

///|
test "AvFormat: streaming custom AVIOContext mux and demux round-trip" {
  // Growable byte buffer backed by user callbacks.
  let buf : Array[Byte] = []
  let pos : Ref[Int32] = { val: 0, }
  let write_calls : Ref[Int32] = { val: 0, }
  let write_seeks : Ref[Int32] = { val: 0, }

  let write_cb = fn(chunk : Bytes) -> Int32 {
    write_calls.val = write_calls.val + 1
    let n = chunk.length()
    let end_pos = pos.val + n
    while buf.length() < end_pos {
      buf.push(b' ')
    }
    for i = 0; i < n; i = i + 1 {
      buf[pos.val + i] = chunk[i]
    }
    pos.val = end_pos
    n
  }
  let write_seek = fn(offset : Int64, whence : Int32) -> Int64 {
    write_seeks.val = write_seeks.val + 1
    if whence == @AvFormat.AVSEEK_SIZE {
      return buf.length().to_int64()
    }
    let base = if whence == @AvFormat.AVSEEK_SET {
      0L
    } else if whence == @AvFormat.AVSEEK_CUR {
      pos.val.to_int64()
    } else if whence == @AvFormat.AVSEEK_END {
      buf.length().to_int64()
    } else {
      return -22L
    }
    let next = base + offset
    if next < 0L {
      return -22L
    }
    pos.val = next.to_int()
    next
  }

  let out = @AvFormat.FormatOutputContext::open_custom_io(
    "matroska",
    write_cb,
    seek_cb=write_seek,
    buffer_size=512,
  )
  let st = out.add_stream(@AvCodec.AV_CODEC_ID_PCM_S16LE)
  out.set_stream_audio(st, 44100, 1)
  out.write_header()
  for k = 0; k < 6; k = k + 1 {
    let pkt = @AvCodec.Packet::with_data(Bytes::make(512, b'*'))
    pkt.set_stream_index(st)
    pkt.set_pts((k * 256).to_int64())
    pkt.set_dts((k * 256).to_int64())
    out.write_packet(pkt)
    pkt.close()
  }
  let _ = out.finalize()
  assert_true(write_calls.val >= 2)
  assert_true(buf.length() > 1000)

  // Demux the streamed buffer in small <= 256-byte chunks via read + seek callbacks.
  let rpos : Ref[Int32] = { val: 0, }
  let read_calls : Ref[Int32] = { val: 0, }
  let read_seeks : Ref[Int32] = { val: 0, }
  let read_cb = fn(max_bytes : Int32) -> Bytes {
    read_calls.val = read_calls.val + 1
    let rem = buf.length() - rpos.val
    if rem <= 0 {
      return b""
    }
    let cap = if max_bytes < 256 { max_bytes } else { 256 }
    let n = if rem < cap { rem } else { cap }
    let chunk : Array[Byte] = []
    for i = 0; i < n; i = i + 1 {
      chunk.push(buf[rpos.val + i])
    }
    rpos.val = rpos.val + n
    Bytes::from_array(chunk)
  }
  let read_seek = fn(offset : Int64, whence : Int32) -> Int64 {
    read_seeks.val = read_seeks.val + 1
    if whence == @AvFormat.AVSEEK_SIZE {
      return buf.length().to_int64()
    }
    let base = if whence == @AvFormat.AVSEEK_SET {
      0L
    } else if whence == @AvFormat.AVSEEK_CUR {
      rpos.val.to_int64()
    } else if whence == @AvFormat.AVSEEK_END {
      buf.length().to_int64()
    } else {
      return -22L
    }
    let next = base + offset
    if next < 0L || next > buf.length().to_int64() {
      return -22L
    }
    rpos.val = next.to_int()
    next
  }

  let inp = @AvFormat.FormatContext::open_custom_io(
    read_cb,
    seek_cb=read_seek,
    format_name="matroska",
    buffer_size=512,
  )
  assert_eq(inp.stream_count(), 1)
  let mut pkt_count = 0
  while true {
    match inp.read_packet() {
      Some(p) => {
        pkt_count = pkt_count + 1
        p.close()
      }
      None => break
    }
  }
  assert_eq(pkt_count, 6)
  assert_true(read_calls.val >= 4)
  assert_true(read_seeks.val >= 1)
  inp.close()

  // Also verify non-seekable streaming demux (seek_cb omitted).
  let rpos2 : Ref[Int32] = { val: 0, }
  let inp2 = @AvFormat.FormatContext::open_custom_io(
    fn(max_bytes) {
      let rem = buf.length() - rpos2.val
      if rem <= 0 {
        return b""
      }
      let n = if rem < max_bytes { rem } else { max_bytes }
      let chunk : Array[Byte] = []
      for i = 0; i < n; i = i + 1 {
        chunk.push(buf[rpos2.val + i])
      }
      rpos2.val = rpos2.val + n
      Bytes::from_array(chunk)
    },
    format_name="matroska",
    buffer_size=512,
  )
  assert_eq(inp2.stream_count(), 1)
  inp2.close()
}
