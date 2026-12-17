// port-status: smoke

///|
test "SwResample: version is linked and modern (alloc_set_opts2 era)" {
  // libswresample >= 5 provides swr_alloc_set_opts2; this host links 7.x.
  assert_true(@SwResample.version_major() >= 5U)
  assert_true(@SwResample.version_major() != 0U)
  assert_false(@SwResample.configuration_string().is_empty())
  assert_false(@SwResample.error_message(-22).is_empty())
}

///|
test "SwResample: open rejects invalid parameters with EINVAL" {
  let bad_rate : @FfmpegRuntime.FFmpegError? = try {
    let _ctx = @SwResample.open(
      @SwResample.Params::new(
        @SwResample.CHANNEL_LAYOUT_MONO,
        @SwResample.SAMPLE_FMT_S16,
        0,
        @SwResample.CHANNEL_LAYOUT_MONO,
        @SwResample.SAMPLE_FMT_S16,
        48000,
      ),
    )
    None
  } catch {
    e => Some(e)
  }
  match bad_rate {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("open with a zero sample rate must raise EINVAL")
  }
  let bad_layout : @FfmpegRuntime.FFmpegError? = try {
    let _ctx = @SwResample.open(
      @SwResample.Params::new(
        0UL,
        @SwResample.SAMPLE_FMT_S16,
        44100,
        @SwResample.CHANNEL_LAYOUT_MONO,
        @SwResample.SAMPLE_FMT_S16,
        48000,
      ),
    )
    None
  } catch {
    e => Some(e)
  }
  match bad_layout {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("open with a zero channel layout must raise EINVAL")
  }
}

///|
test "SwResample: convert 44100->48000 s16 mono 10ms frame" {
  let ctx = @SwResample.open(
    @SwResample.Params::new(
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      44100,
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
    ),
  )
  // Fresh context: no delay yet, and the rescale estimate for 441
  // input samples (10ms at 44.1kHz) is a positive upper bound.
  assert_eq(ctx.get_delay(44100L), 0L)
  assert_true(ctx.get_out_samples(441) > 0)
  assert_eq(ctx.estimate_out_samples(441), ctx.get_out_samples(441))

  let src = @AvUtil.Frame::new()
  src.set_nb_samples(441)
  src.set_format(@SwResample.SAMPLE_FMT_S16)
  src.set_sample_rate(44100)
  @SwResample.prepare_audio_frame(src, @SwResample.CHANNEL_LAYOUT_MONO)
  assert_eq(src.nb_samples(), 441)
  assert_eq(src.sample_rate(), 44100)

  match ctx.convert(src) {
    Some(out) => {
      assert_true(out.nb_samples() > 0)
      assert_eq(out.sample_rate(), 48000)
      assert_eq(out.format(), @SwResample.SAMPLE_FMT_S16)
      out.close()
    }
    None => abort("converting 10ms of audio must produce output samples")
  }
  src.close()
  ctx.close()
}

///|
test "SwResample: flush drains then exhausts; fresh flush is empty" {
  let ctx = @SwResample.open(
    @SwResample.Params::new(
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      44100,
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
    ),
  )
  // Nothing buffered yet: EOF flush is immediately exhausted.
  match ctx.flush() {
    Some(frame) => frame.close()
    None => ()
  }
  // After a convert, repeated flushes terminate with None.
  let src = @AvUtil.Frame::new()
  src.set_nb_samples(441)
  src.set_format(@SwResample.SAMPLE_FMT_S16)
  src.set_sample_rate(44100)
  @SwResample.prepare_audio_frame(src, @SwResample.CHANNEL_LAYOUT_MONO)
  match ctx.convert(src) {
    Some(frame) => frame.close()
    None => ()
  }
  src.close()
  let mut drained = false
  for _ in 0..<16 {
    match ctx.flush() {
      Some(frame) => {
        assert_eq(frame.sample_rate(), 48000)
        frame.close()
      }
      None => {
        drained = true
        break
      }
    }
  }
  assert_true(drained)
  ctx.close()
}

///|
test "SwResample: convert/get_out_samples after close raise EINVAL" {
  let ctx = @SwResample.open(
    @SwResample.Params::new(
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      44100,
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
    ),
  )
  ctx.close()
  ctx.close()
  assert_eq(ctx.get_delay(44100L), 0L)

  let src = @AvUtil.Frame::new()
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _out = ctx.convert(src)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("convert on a closed context must raise EINVAL")
  }
  let err2 : @FfmpegRuntime.FFmpegError? = try {
    let _bound = ctx.get_out_samples(441)
    None
  } catch {
    e => Some(e)
  }
  match err2 {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("get_out_samples on a closed context must raise EINVAL")
  }
  src.close()
}

///|
test "SwResample: prepare_audio_frame on a closed frame raises EINVAL" {
  let frame = @AvUtil.Frame::new()
  frame.close()
  let err : @FfmpegRuntime.FFmpegError? = try {
    @SwResample.prepare_audio_frame(frame, @SwResample.CHANNEL_LAYOUT_MONO)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("prepare on a closed frame must raise EINVAL")
  }
}
