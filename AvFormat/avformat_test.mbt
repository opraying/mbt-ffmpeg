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
