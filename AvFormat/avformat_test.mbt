// port-status: smoke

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
  let ctx = @AvFormat.open_input(@utf8.encode("AvFormat/testdata/tone.wav"))
  assert_eq(ctx.stream_count(), 1)
  assert_eq(ctx.stream_codec_name(0), Some("pcm_s16le"))
  assert_eq(ctx.stream_media_type(0), Some(@AvFormat.AVMEDIA_TYPE_AUDIO))
  match ctx.stream_codec_id(0) {
    Some(id) => assert_true(id > 0)
    None => abort("stream 0 of the WAV fixture must have a codec id")
  }
  assert_eq(ctx.find_best_stream(@AvFormat.AVMEDIA_TYPE_AUDIO), Some(0))
  assert_eq(ctx.find_best_stream(@AvFormat.AVMEDIA_TYPE_VIDEO), None)
  assert_eq(ctx.stream_codec_id(1), None)
  assert_eq(ctx.stream_codec_id(-1), None)
  assert_eq(ctx.stream_media_type(1), None)
  assert_eq(ctx.stream_media_type(-1), None)
  ctx.close()
}

///|
test "AvFormat: read_packet demuxes the WAV fixture until EOF" {
  let ctx = @AvFormat.open_input(@utf8.encode("AvFormat/testdata/tone.wav"))
  let mut count = 0
  let mut saw_eof = false
  while !saw_eof {
    match ctx.read_packet() {
      Some(pkt) => {
        assert_eq(pkt.stream_index(), 0)
        count += 1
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
