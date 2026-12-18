// port-status: accepted

///|
test "SwResample (js): sample-format and channel-layout helpers" {
  assert_eq(@SwResample.SAMPLE_FMT_U8, 0)
  assert_eq(@SwResample.SAMPLE_FMT_S16, 1)
  assert_eq(@SwResample.SAMPLE_FMT_FLT, 3)
  assert_eq(@SwResample.SAMPLE_FMT_DBL, 4)
  assert_eq(@SwResample.SAMPLE_FMT_U8P, 5)
  assert_eq(@SwResample.SAMPLE_FMT_S16P, 6)
  assert_eq(@SwResample.SAMPLE_FMT_FLTP, 8)
  assert_eq(@SwResample.SAMPLE_FMT_DBLP, 9)
  assert_true(@SwResample.sample_fmt_is_planar(@SwResample.SAMPLE_FMT_FLTP))
  assert_false(@SwResample.sample_fmt_is_planar(@SwResample.SAMPLE_FMT_S16))
  assert_eq(
    @SwResample.sample_fmt_bytes_per_sample(@SwResample.SAMPLE_FMT_S16),
    2,
  )
  assert_eq(
    @SwResample.sample_fmt_packed(@SwResample.SAMPLE_FMT_S16P),
    @SwResample.SAMPLE_FMT_S16,
  )
  assert_eq(
    @SwResample.sample_fmt_planar(@SwResample.SAMPLE_FMT_FLT),
    @SwResample.SAMPLE_FMT_FLTP,
  )
  assert_eq(@SwResample.sample_fmt_name(@SwResample.SAMPLE_FMT_U8P), "u8p")
  assert_eq(
    @SwResample.channel_layout_nb_channels(@SwResample.CHANNEL_LAYOUT_MONO),
    1,
  )
  assert_eq(
    @SwResample.channel_layout_nb_channels(@SwResample.CHANNEL_LAYOUT_STEREO),
    2,
  )
  assert_eq(
    @SwResample.channel_layout_nb_channels(@SwResample.CHANNEL_LAYOUT_5POINT1),
    6,
  )
  assert_eq(@SwResample.pcm_buffer_size(@SwResample.SAMPLE_FMT_S16, 10, 2), 40)
  assert_eq(@SwResample.version_major(), 0U)
  assert_eq(@SwResample.configuration_string(), "js-wasm (uninitialized)")
}

///|
test "SwResample (js): open reports NotInitialized when Wasm not loaded" {
  let params = @SwResample.Params::new(
    @SwResample.CHANNEL_LAYOUT_MONO,
    @SwResample.SAMPLE_FMT_S16,
    44100,
    @SwResample.CHANNEL_LAYOUT_STEREO,
    @SwResample.SAMPLE_FMT_FLTP,
    48000,
  )
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @SwResample.open(params)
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
test "SwResample (js): invalid open params raise EINVAL without Wasm" {
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = @SwResample.open(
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
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("zero sample rate must raise EINVAL on js")
  }
}

///|
test "SwResample (js): prepare_audio_frame reports NotInitialized" {
  let frame = @AvUtil.Frame::new()
  frame.set_nb_samples(64)
  frame.set_format(@SwResample.SAMPLE_FMT_S16)
  frame.set_sample_rate(48000)
  let err : @FfmpegRuntime.FFmpegError? = try {
    @SwResample.prepare_audio_frame(frame, @SwResample.CHANNEL_LAYOUT_MONO)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.NotInitialized)
    None => abort("expected NotInitialized for prepare_audio_frame")
  }
  frame.close()
}
