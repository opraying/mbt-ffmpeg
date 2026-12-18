// port-status: accepted

///|
fn s16_le_from_i16(samples : Array[Int32]) -> Bytes {
  Bytes::makei(samples.length() * 2, fn(i) {
    let s = samples[i / 2]
    let u = s & 0xFFFF
    if i % 2 == 0 {
      (u & 0xFF).to_byte()
    } else {
      ((u >> 8) & 0xFF).to_byte()
    }
  })
}

///|
fn read_s16_le(buf : Bytes, i : Int32) -> Int32 {
  let lo = buf[i * 2].to_int()
  let hi = buf[i * 2 + 1].to_int()
  let u = lo | (hi << 8)
  if u >= 32768 {
    u - 65536
  } else {
    u
  }
}

///|
fn square_s16(n : Int32, amp : Int32) -> Bytes {
  Bytes::makei(n * 2, fn(i) {
    let sample_i = i / 2
    let s = if sample_i / 16 % 2 == 0 { amp } else { 0 - amp }
    let u = s & 0xFFFF
    if i % 2 == 0 {
      (u & 0xFF).to_byte()
    } else {
      ((u >> 8) & 0xFF).to_byte()
    }
  })
}

///|
fn s16_energy(buf : Bytes, n : Int32) -> Bool {
  for i in 0..<n {
    if read_s16_le(buf, i) != 0 {
      return true
    }
  }
  false
}

///|
test "SwResample: version is linked and modern (alloc_set_opts2 era)" {
  // libswresample 4.5+ (FFmpeg 5.1+) provides swr_alloc_set_opts2.
  // Ubuntu 24.04 ships libswresample 4.x / FFmpeg 6.1, so accept major >= 4.
  assert_true(@SwResample.version_major() >= 4U)
  assert_true(@SwResample.version_major() != 0U)
  assert_false(@SwResample.configuration_string().is_empty())
  assert_false(@SwResample.error_message(-22).is_empty())
}

///|
test "SwResample: sample-format and channel-layout helpers" {
  assert_eq(@SwResample.SAMPLE_FMT_U8, 0)
  assert_eq(@SwResample.SAMPLE_FMT_S16, 1)
  assert_eq(@SwResample.SAMPLE_FMT_S32, 2)
  assert_eq(@SwResample.SAMPLE_FMT_FLT, 3)
  assert_eq(@SwResample.SAMPLE_FMT_DBL, 4)
  assert_eq(@SwResample.SAMPLE_FMT_U8P, 5)
  assert_eq(@SwResample.SAMPLE_FMT_S16P, 6)
  assert_eq(@SwResample.SAMPLE_FMT_S32P, 7)
  assert_eq(@SwResample.SAMPLE_FMT_FLTP, 8)
  assert_eq(@SwResample.SAMPLE_FMT_DBLP, 9)
  assert_true(@SwResample.sample_fmt_is_planar(@SwResample.SAMPLE_FMT_FLTP))
  assert_true(@SwResample.sample_fmt_is_planar(@SwResample.SAMPLE_FMT_S16P))
  assert_false(@SwResample.sample_fmt_is_planar(@SwResample.SAMPLE_FMT_S16))
  assert_false(@SwResample.sample_fmt_is_planar(@SwResample.SAMPLE_FMT_FLT))
  assert_eq(
    @SwResample.sample_fmt_bytes_per_sample(@SwResample.SAMPLE_FMT_U8),
    1,
  )
  assert_eq(
    @SwResample.sample_fmt_bytes_per_sample(@SwResample.SAMPLE_FMT_S16),
    2,
  )
  assert_eq(
    @SwResample.sample_fmt_bytes_per_sample(@SwResample.SAMPLE_FMT_FLT),
    4,
  )
  assert_eq(
    @SwResample.sample_fmt_bytes_per_sample(@SwResample.SAMPLE_FMT_FLTP),
    4,
  )
  assert_eq(
    @SwResample.sample_fmt_bytes_per_sample(@SwResample.SAMPLE_FMT_DBL),
    8,
  )
  assert_eq(
    @SwResample.sample_fmt_packed(@SwResample.SAMPLE_FMT_FLTP),
    @SwResample.SAMPLE_FMT_FLT,
  )
  assert_eq(
    @SwResample.sample_fmt_planar(@SwResample.SAMPLE_FMT_S16),
    @SwResample.SAMPLE_FMT_S16P,
  )
  assert_eq(@SwResample.sample_fmt_name(@SwResample.SAMPLE_FMT_S16), "s16")
  assert_eq(@SwResample.sample_fmt_name(@SwResample.SAMPLE_FMT_FLTP), "fltp")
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
  assert_eq(
    @SwResample.channel_layout_nb_channels(@SwResample.CHANNEL_LAYOUT_7POINT1),
    8,
  )
  assert_eq(
    @SwResample.pcm_buffer_size(@SwResample.SAMPLE_FMT_S16, 1024, 1),
    2048,
  )
  assert_eq(@SwResample.pcm_buffer_size(@SwResample.SAMPLE_FMT_FLT, 10, 2), 80)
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
  let bad_fmt : @FfmpegRuntime.FFmpegError? = try {
    let _ctx = @SwResample.open(
      @SwResample.Params::new(
        @SwResample.CHANNEL_LAYOUT_MONO,
        @SwResample.SAMPLE_FMT_NONE,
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
  match bad_fmt {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("open with SAMPLE_FMT_NONE must raise EINVAL")
  }
}

///|
test "SwResample: 44100->48000 s16 mono produces non-zero samples" {
  let n = 1024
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
  assert_true(ctx.is_initialized())
  assert_eq(ctx.get_delay(44100L), 0L)
  let bound = ctx.get_out_samples(n)
  assert_true(bound > 0)
  assert_eq(ctx.estimate_out_samples(n), bound)
  // 1024 samples at 44.1kHz rescale to ~1114 at 48kHz; the bound is an
  // upper estimate so it must sit in a generous window around that.
  assert_true(bound >= 1024)
  assert_true(bound < 2048)

  let src = @SwResample.alloc_audio_frame(
    n,
    @SwResample.SAMPLE_FMT_S16,
    44100,
    @SwResample.CHANNEL_LAYOUT_MONO,
  )
  src.copy_plane_from(0, square_s16(n, 16000))

  let mut produced = 0
  let mut energy = false
  match ctx.convert(src) {
    Some(out) => {
      assert_eq(out.sample_rate(), 48000)
      assert_eq(out.format(), @SwResample.SAMPLE_FMT_S16)
      let ns = out.nb_samples()
      assert_true(ns > 0)
      produced = produced + ns
      let nbytes = @SwResample.pcm_buffer_size(
        @SwResample.SAMPLE_FMT_S16,
        ns,
        1,
      )
      match out.plane_bytes(0, nbytes) {
        Some(pcm) => energy = s16_energy(pcm, ns.to_int())
        None => abort("output plane missing")
      }
      out.close()
    }
    None => abort("converting 1024 samples must produce output")
  }

  for _ in 0..<16 {
    let flushed = @AvUtil.Frame::new()
    ctx.flush(flushed)
    let ns = flushed.nb_samples()
    if ns <= 0 {
      flushed.close()
      break
    }
    produced = produced + ns
    let nbytes = @SwResample.pcm_buffer_size(@SwResample.SAMPLE_FMT_S16, ns, 1)
    match flushed.plane_bytes(0, nbytes) {
      Some(pcm) => if s16_energy(pcm, ns.to_int()) { energy = true }
      None => ()
    }
    flushed.close()
  }
  assert_true(produced > 1000)
  assert_true(produced < 1400)
  assert_true(energy)
  src.close()
  ctx.close()
  assert_false(ctx.is_initialized())
}

///|
test "SwResample: convert_bytes S16 <-> FLT round-trip" {
  let n = 256
  let samples : Array[Int32] = Array::make(n, 0)
  samples[0] = 16384
  samples[1] = -16384
  samples[2] = 0
  samples[3] = 32767
  samples[4] = -32768
  for i in 5..<n {
    samples[i] = if i % 2 == 0 { 8000 } else { 0 - 8000 }
  }
  let src = s16_le_from_i16(samples)

  let to_flt = @SwResample.open(
    @SwResample.Params::new(
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_FLT,
      48000,
    ),
  )
  let flt = to_flt.convert_bytes(src, n)
  assert_true(flt.length() >= n * 4)
  // Drain any filter delay so the next context starts clean.
  let _tail = to_flt.convert_bytes(b"", 0)
  to_flt.close()

  let to_s16 = @SwResample.open(
    @SwResample.Params::new(
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_FLT,
      48000,
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
    ),
  )
  let back = to_s16.convert_bytes(flt, n)
  let _tail2 = to_s16.convert_bytes(b"", 0)
  to_s16.close()
  assert_true(back.length() >= n * 2)
  // Same-rate format conversion is bit-exact for these amplitudes
  // (16384 == 0.5 * 32768). Allow ±1 LSB of rounding on the extremes.
  assert_true((read_s16_le(back, 0) - 16384).abs() <= 1)
  assert_true((read_s16_le(back, 1) + 16384).abs() <= 1)
  assert_eq(read_s16_le(back, 2), 0)
  assert_true(read_s16_le(back, 3) >= 32766)
  assert_true(read_s16_le(back, 4) <= 0 - 32767)
}

///|
test "SwResample: convert_frame S16 packed -> FLTP planar" {
  let n = 128
  let ctx = @SwResample.open(
    @SwResample.Params::new(
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_FLTP,
      48000,
    ),
  )
  let src = @SwResample.alloc_audio_frame(
    n,
    @SwResample.SAMPLE_FMT_S16,
    48000,
    @SwResample.CHANNEL_LAYOUT_MONO,
  )
  src.copy_plane_from(0, square_s16(n, 16384))
  let dst = @AvUtil.Frame::new()
  ctx.convert_frame(src, dst)
  assert_eq(dst.format(), @SwResample.SAMPLE_FMT_FLTP)
  assert_eq(dst.sample_rate(), 48000)
  assert_true(dst.nb_samples() > 0)
  assert_true(dst.has_plane(0))
  let nbytes = @SwResample.pcm_buffer_size(
    @SwResample.SAMPLE_FMT_FLTP,
    dst.nb_samples(),
    1,
  )
  match dst.plane_bytes(0, nbytes) {
    Some(pcm) => {
      let mut nonzero = false
      for i in 0..<pcm.length() {
        if pcm[i] != b'\x00' {
          nonzero = true
          break
        }
      }
      assert_true(nonzero)
    }
    None => abort("FLTP plane missing")
  }
  dst.close()
  src.close()
  ctx.close()
}

///|
test "SwResample: mono -> stereo copies signal onto both channels" {
  let n = 256
  let ctx = @SwResample.open(
    @SwResample.Params::new(
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
      @SwResample.CHANNEL_LAYOUT_STEREO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
    ),
  )
  let src_pcm = square_s16(n, 12000)
  let out = ctx.convert_bytes(src_pcm, n)
  let _drain = ctx.convert_bytes(b"", 0)
  let out_samples = out.length() / 4 // stereo s16
  assert_true(out_samples >= n)
  let mut left_e = false
  let mut right_e = false
  for i in 0..<out_samples {
    let l = read_s16_le(out, i * 2)
    let r = read_s16_le(out, i * 2 + 1)
    if l != 0 {
      left_e = true
    }
    if r != 0 {
      right_e = true
    }
    // Dual-mono upmix: channels stay equal (or both silent while
    // the resampler delay is flushing zeros).
    if l != 0 || r != 0 {
      assert_eq(l, r)
    }
  }
  assert_true(left_e)
  assert_true(right_e)
  ctx.close()
}

///|
test "SwResample: stereo -> mono mixdown stays non-zero" {
  let n = 128
  let ctx = @SwResample.open(
    @SwResample.Params::new(
      @SwResample.CHANNEL_LAYOUT_STEREO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
    ),
  )
  // Packed stereo: L R L R ... with energy only on the left.
  let packed = Bytes::makei(n * 4, fn(i) {
    let frame = i / 4
    let byte_in_frame = i % 4
    if byte_in_frame == 0 {
      // left low byte of 10000 = 0x2710
      (10000 & 0xFF).to_byte()
    } else if byte_in_frame == 1 {
      ((10000 >> 8) & 0xFF).to_byte()
    } else {
      let _ = frame
      b'\x00'
    }
  })
  let out = ctx.convert_bytes(packed, n)
  let _drain = ctx.convert_bytes(b"", 0)
  assert_true(out.length() >= n * 2)
  assert_true(s16_energy(out, n))
  ctx.close()
}

///|
test "SwResample: delay/flush drains remaining samples" {
  let n = 512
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
  let src = @SwResample.alloc_audio_frame(
    n,
    @SwResample.SAMPLE_FMT_S16,
    44100,
    @SwResample.CHANNEL_LAYOUT_MONO,
  )
  src.copy_plane_from(0, square_s16(n, 8000))
  match ctx.convert(src) {
    Some(frame) => frame.close()
    None => ()
  }
  // Rate conversion typically leaves a positive delay.
  assert_true(ctx.get_delay(48000L) >= 0L)
  let mut drained = false
  let mut flush_samples = 0
  for _ in 0..<16 {
    let out = @AvUtil.Frame::new()
    ctx.flush(out)
    let ns = out.nb_samples()
    out.close()
    if ns <= 0 {
      drained = true
      break
    }
    flush_samples = flush_samples + ns
  }
  assert_true(drained)
  // A subsequent flush on an exhausted resampler is empty, not an error.
  let empty = @AvUtil.Frame::new()
  ctx.flush(empty)
  assert_eq(empty.nb_samples(), 0)
  empty.close()
  src.close()
  ctx.close()
  assert_true(flush_samples >= 0)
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
  assert_false(ctx.is_initialized())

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
  let err3 : @FfmpegRuntime.FFmpegError? = try {
    let _ = ctx.convert_bytes(b"\x00\x00", 1)
    None
  } catch {
    e => Some(e)
  }
  match err3 {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("convert_bytes on a closed context must raise EINVAL")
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

///|
test "SwResample: convert_bytes rejects a truncated input buffer" {
  let ctx = @SwResample.open(
    @SwResample.Params::new(
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      48000,
    ),
  )
  let err : @FfmpegRuntime.FFmpegError? = try {
    let _ = ctx.convert_bytes(b"\x00", 8)
    None
  } catch {
    e => Some(e)
  }
  match err {
    Some(@FfmpegRuntime.FFmpegError(code~, ..)) => assert_eq(code, -22)
    None => abort("truncated convert_bytes input must raise EINVAL")
  }
  ctx.close()
}
