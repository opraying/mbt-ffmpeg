// port-status: accepted

///|
test "AvUtil: configuration string is a copied non-empty string" {
  let s = @AvUtil.configuration_string()
  assert_false(s.is_empty())
  assert_eq(@AvUtil.configuration_string(), s)
}

///|
test "AvUtil: error_message passthrough works" {
  assert_false(@AvUtil.error_message(-22).is_empty())
}

///|
test "AvUtil: rescale_q matches rational arithmetic" {
  assert_eq(@AvUtil.rescale_from_microseconds(1_000_000L, 1L, 1000L), 1000L)
  assert_eq(@AvUtil.rescale_q(42L, 1L, 25L, 1L, 25L), 42L)
  assert_eq(
    @AvUtil.rescale_q(
      1L,
      1L,
      25L,
      @AvUtil.AV_TIME_BASE_Q_NUM,
      @AvUtil.AV_TIME_BASE_Q_DEN,
    ),
    40_000L,
  )
}

///|
test "AvUtil: Rational struct integrates with rescale_q" {
  let q25 = @AvUtil.Rational::new(1L, 25L)
  assert_true(q25.is_valid())
  assert_false(@AvUtil.Rational::new(1L, 0L).is_valid())
  assert_eq(q25.rescale(1L, @AvUtil.time_base_q()), 40_000L)
  assert_eq(@AvUtil.rescale_q_rational(42L, q25, q25), 42L)
  assert_eq(
    @AvUtil.time_base_q(),
    @AvUtil.Rational::new(
      @AvUtil.AV_TIME_BASE_Q_NUM,
      @AvUtil.AV_TIME_BASE_Q_DEN,
    ),
  )
}

///|
test "AvUtil: Frame alloc defaults and field setters round-trip" {
  let frame = @AvUtil.Frame::new()
  assert_false(frame.is_closed())
  assert_eq(frame.width(), 0)
  assert_eq(frame.height(), 0)
  assert_eq(frame.format(), @AvUtil.PIX_FMT_NONE)
  assert_eq(frame.nb_samples(), 0)
  assert_eq(frame.sample_rate(), 0)
  assert_false(frame.has_plane(0))
  assert_eq(frame.plane_linesize(0), 0)

  frame.set_width(640)
  frame.set_height(360)
  frame.set_format(@AvUtil.PIX_FMT_YUV420P)
  frame.set_nb_samples(1024)
  frame.set_sample_rate(48000)
  assert_eq(frame.width(), 640)
  assert_eq(frame.height(), 360)
  assert_eq(frame.format(), @AvUtil.PIX_FMT_YUV420P)
  assert_eq(frame.nb_samples(), 1024)
  assert_eq(frame.sample_rate(), 48000)
  frame.close()
}

///|
test "AvUtil: Frame close is idempotent and reads as empty afterwards" {
  let frame = @AvUtil.Frame::new()
  frame.set_width(320)
  frame.set_format(@AvUtil.PIX_FMT_RGB24)
  frame.close()
  frame.close()
  assert_true(frame.is_closed())
  assert_eq(frame.width(), 0)
  assert_eq(frame.format(), @AvUtil.PIX_FMT_NONE)
  assert_false(frame.has_plane(0))
  assert_eq(frame.plane_bytes(0, 4), None)
  frame.set_width(1)
  frame.unref()
  assert_eq(frame.width(), 0)
}

///|
test "AvUtil: Frame get_buffer allocates planes and safe Bytes copy round-trips" {
  let frame = @AvUtil.Frame::new()
  frame.set_width(64)
  frame.set_height(48)
  frame.set_format(@AvUtil.PIX_FMT_YUV420P)
  frame.get_buffer(0)
  assert_true(frame.has_plane(0))
  assert_true(frame.has_plane(1))
  assert_true(frame.plane_linesize(0) >= 64)
  assert_false(frame.has_plane(@AvUtil.AV_NUM_DATA_POINTERS))
  assert_eq(frame.plane_linesize(-1), 0)

  let payload : Bytes = b"\x11\x22\x33\x44"
  frame.copy_plane_from(0, payload)
  assert_eq(frame.plane_bytes(0, 4), Some(payload))
  assert_eq(frame.plane_bytes(0, -1), None)
  frame.close()
}

///|
test "AvUtil: Frame ref_from copies fields and unref releases them" {
  let src = @AvUtil.Frame::new()
  src.set_width(1920)
  src.set_height(1080)
  src.set_format(@AvUtil.PIX_FMT_NV12)
  src.get_buffer(0)
  let dst = @AvUtil.Frame::new()
  dst.ref_from(src)
  assert_eq(dst.width(), 1920)
  assert_eq(dst.height(), 1080)
  assert_eq(dst.format(), @AvUtil.PIX_FMT_NV12)
  dst.unref()
  assert_eq(dst.width(), 0)
  assert_false(dst.is_closed())
  assert_false(src.is_closed())
  assert_eq(src.width(), 1920)
  dst.close()
  src.close()
}

///|
test "AvUtil: Frame make_writable unshares a refcounted frame" {
  let src = @AvUtil.Frame::new()
  src.set_width(64)
  src.set_height(64)
  src.set_format(@AvUtil.PIX_FMT_RGB24)
  src.get_buffer(0)
  let frame = @AvUtil.Frame::new()
  frame.ref_from(src)
  frame.make_writable()
  assert_true(frame.is_writable())
  frame.close()
  src.close()
}

///|
test "AvUtil: Dictionary set/get round-trip, overwrite, count" {
  let dict = @AvUtil.Dictionary::new()
  assert_eq(dict.count(), 0)
  assert_eq(dict.get("title"), None)

  dict.set("title", "probe")
  dict.set("artist", "mbt")
  assert_eq(dict.count(), 2)
  assert_eq(dict.get("title"), Some("probe"))
  assert_eq(dict.get("artist"), Some("mbt"))
  assert_eq(dict.get("missing"), None)

  dict.set("title", "probe-v2")
  dict.set("empty", "")
  assert_eq(dict.count(), 3)
  assert_eq(dict.get("title"), Some("probe-v2"))
  assert_eq(dict.get("empty"), Some(""))
  dict.close()
}

///|
test "AvUtil: Dictionary close is idempotent and empties lookups" {
  let dict = @AvUtil.Dictionary::new()
  dict.set("k", "v")
  dict.close()
  dict.close()
  assert_eq(dict.count(), 0)
  assert_eq(dict.get("k"), None)
}

///|
test "AvUtil: Rational from_int/zero/to_double/inv/reduce/add/sub/mul/div/cmp" {
  let half = @AvUtil.Rational::new(1L, 2L)
  let third = @AvUtil.Rational::new(1L, 3L)
  assert_eq(@AvUtil.Rational::from_int(4L), @AvUtil.Rational::new(4L, 1L))
  assert_eq(@AvUtil.Rational::zero(), @AvUtil.Rational::new(0L, 1L))
  assert_eq(half.to_double(), 0.5)
  assert_eq(half.q2d(), 0.5)
  assert_eq(half.inv(), @AvUtil.Rational::new(2L, 1L))
  assert_eq(@AvUtil.Rational::new(2L, 4L).reduce(), half)
  assert_eq(half.add(third), @AvUtil.Rational::new(5L, 6L))
  assert_eq(half.sub(third), @AvUtil.Rational::new(1L, 6L))
  assert_eq(half.mul(third), @AvUtil.Rational::new(1L, 6L))
  assert_eq(half.div(third), @AvUtil.Rational::new(3L, 2L))
  assert_eq(half.cmp(third), 1)
  assert_eq(third.cmp(half), -1)
  assert_eq(half.cmp(@AvUtil.Rational::new(2L, 4L)), 0)
  assert_eq(
    @AvUtil.rescale_q_rational(1L, half, @AvUtil.time_base_q()),
    half.rescale(1L, @AvUtil.time_base_q()),
  )
  assert_eq(
    @AvUtil.rescale_q_rnd(
      5L,
      @AvUtil.Rational::new(1L, 2L),
      @AvUtil.Rational::new(1L, 1L),
      @AvUtil.AV_ROUND_ZERO,
    ),
    2L,
  )
  assert_eq(
    @AvUtil.rescale_q_rnd(
      5L,
      @AvUtil.Rational::new(1L, 2L),
      @AvUtil.Rational::new(1L, 1L),
      @AvUtil.AV_ROUND_UP,
    ),
    3L,
  )
  assert_eq(
    @AvUtil.rescale_q_rnd(
      @AvUtil.AV_NOPTS_VALUE,
      half,
      third,
      @AvUtil.AV_ROUND_UP | @AvUtil.AV_ROUND_PASS_MINMAX,
    ),
    @AvUtil.AV_NOPTS_VALUE,
  )
}

///|
test "AvUtil: Dictionary remove, entries, keys, copy, parse_string, is_empty" {
  let dict = @AvUtil.Dictionary::new()
  assert_true(dict.is_empty())
  dict.set("title", "probe")
  dict.set("artist", "mbt")
  assert_false(dict.is_empty())
  dict.remove("artist")
  assert_eq(dict.get("artist"), None)
  assert_eq(dict.count(), 1)
  dict.parse_string("album=demo:year=2026", "=", ":")
  assert_eq(dict.get("album"), Some("demo"))
  assert_eq(dict.get("year"), Some("2026"))
  let ents = dict.entries()
  assert_true(ents.length() >= 3)
  let ks = dict.keys()
  assert_eq(ks.length(), ents.length())
  let copied = dict.copy()
  assert_eq(copied.get("title"), Some("probe"))
  assert_eq(copied.get("album"), Some("demo"))
  copied.set("title", "other")
  assert_eq(dict.get("title"), Some("probe"))
  dict.close()
  copied.close()
}

///|
test "AvUtil: Frame pts/dts/duration/time_base/key/color/audio extras round-trip" {
  let frame = @AvUtil.Frame::new()
  assert_eq(frame.pts(), @AvUtil.AV_NOPTS_VALUE)
  assert_eq(frame.pkt_dts(), @AvUtil.AV_NOPTS_VALUE)
  assert_eq(frame.duration(), 0L)
  assert_false(frame.key_frame())
  assert_false(frame.is_key_frame())
  assert_eq(frame.pict_type(), @AvUtil.AV_PICTURE_TYPE_NONE)
  assert_eq(frame.channels(), 0)

  frame.set_pts(90000L)
  frame.set_pkt_dts(90000L)
  frame.set_duration(3000L)
  frame.set_time_base(@AvUtil.Rational::new(1L, 90000L))
  frame.set_key_frame(true)
  frame.set_pict_type(@AvUtil.AV_PICTURE_TYPE_I)
  frame.set_color_range(@AvUtil.AVCOL_RANGE_JPEG)
  frame.set_color_primaries(1)
  frame.set_color_trc(1)
  frame.set_colorspace(1)
  frame.set_channels(2)
  assert_eq(frame.pts(), 90000L)
  assert_eq(frame.pkt_dts(), 90000L)
  assert_eq(frame.duration(), 3000L)
  assert_eq(frame.time_base(), @AvUtil.Rational::new(1L, 90000L))
  assert_true(frame.key_frame())
  assert_true(frame.is_key_frame())
  assert_eq(frame.pict_type(), @AvUtil.AV_PICTURE_TYPE_I)
  assert_eq(frame.color_range(), @AvUtil.AVCOL_RANGE_JPEG)
  assert_eq(frame.color_primaries(), 1)
  assert_eq(frame.color_trc(), 1)
  assert_eq(frame.colorspace(), 1)
  assert_eq(frame.channels(), 2)
  assert_false(frame.ch_layout_describe().is_empty())

  let clone = frame.clone()
  assert_eq(clone.pts(), 90000L)
  assert_eq(clone.channels(), 2)
  clone.set_pts(1L)
  assert_eq(frame.pts(), 90000L)

  let dst = @AvUtil.Frame::new()
  dst.copy_props(frame)
  assert_eq(dst.pts(), 90000L)
  assert_eq(dst.pict_type(), @AvUtil.AV_PICTURE_TYPE_I)
  assert_eq(dst.width(), 0)

  frame.close()
  clone.close()
  dst.close()
}

///|
test "AvUtil: Frame linesize alias and copy_props does not copy buffers" {
  let src = @AvUtil.Frame::new()
  src.set_width(32)
  src.set_height(16)
  src.set_format(@AvUtil.PIX_FMT_RGB24)
  src.get_buffer(0)
  src.set_pts(42L)
  assert_eq(src.linesize(0), src.plane_linesize(0))
  assert_true(src.linesize(0) >= 32 * 3 || src.linesize(0) >= 32)

  let dst = @AvUtil.Frame::new()
  dst.copy_props(src)
  assert_eq(dst.pts(), 42L)
  assert_false(dst.has_plane(0))
  dst.close()
  src.close()
}

///|
test "AvUtil: PixelFormat / SampleFormat / MediaType / ChannelLayout queries" {
  match @AvUtil.PixelFormat::from_name("yuv420p") {
    Some(fmt) => {
      assert_eq(fmt.to_int(), @AvUtil.AV_PIX_FMT_YUV420P)
      assert_eq(fmt.name(), "yuv420p")
      assert_eq(fmt.nb_components(), 3)
      assert_eq(fmt.bits_per_pixel(), 12)
      assert_true(fmt.is_planar())
      assert_false(fmt.is_rgb())
      assert_false(fmt.has_alpha())
    }
    None => abort("yuv420p must resolve")
  }
  match @AvUtil.PixelFormat::from_name("rgba") {
    Some(fmt) => {
      assert_eq(fmt.to_int(), @AvUtil.AV_PIX_FMT_RGBA)
      assert_true(fmt.is_rgb())
      assert_true(fmt.has_alpha())
      assert_false(fmt.is_planar())
      assert_eq(fmt.bits_per_pixel(), 32)
    }
    None => abort("rgba must resolve")
  }
  assert_eq(@AvUtil.PixelFormat::from_name("nope"), None)
  assert_eq(
    @AvUtil.PixelFormat::from_int(@AvUtil.AV_PIX_FMT_BGRA).name(),
    "bgra",
  )
  assert_eq(
    @AvUtil.PixelFormat::from_int(@AvUtil.AV_PIX_FMT_NV12).bits_per_pixel(),
    12,
  )
  assert_eq(
    @AvUtil.PixelFormat::from_int(@AvUtil.AV_PIX_FMT_GRAY8).nb_components(),
    1,
  )

  match @AvUtil.SampleFormat::from_name("s16") {
    Some(fmt) => {
      assert_eq(fmt.to_int(), @AvUtil.AV_SAMPLE_FMT_S16)
      assert_eq(fmt.name(), "s16")
      assert_eq(fmt.bytes_per_sample(), 2)
      assert_false(fmt.is_planar())
      assert_eq(fmt.get_planar().to_int(), @AvUtil.AV_SAMPLE_FMT_S16P)
      assert_eq(fmt.get_packed().to_int(), @AvUtil.AV_SAMPLE_FMT_S16)
    }
    None => abort("s16 must resolve")
  }
  match @AvUtil.SampleFormat::from_name("fltp") {
    Some(fmt) => {
      assert_true(fmt.is_planar())
      assert_eq(fmt.get_packed().to_int(), @AvUtil.AV_SAMPLE_FMT_FLT)
      assert_eq(fmt.bytes_per_sample(), 4)
    }
    None => abort("fltp must resolve")
  }
  match @AvUtil.SampleFormat::from_name("u8p") {
    Some(fmt) => assert_eq(fmt.name(), "u8p")
    None => abort("u8p must resolve")
  }
  match @AvUtil.SampleFormat::from_name("dbl") {
    Some(fmt) => assert_eq(fmt.bytes_per_sample(), 8)
    None => abort("dbl must resolve")
  }

  assert_eq(@AvUtil.media_type_string(@AvUtil.AVMEDIA_TYPE_VIDEO), "video")
  assert_eq(@AvUtil.media_type_string(@AvUtil.AVMEDIA_TYPE_AUDIO), "audio")
  assert_eq(@AvUtil.media_type_string(@AvUtil.AVMEDIA_TYPE_DATA), "data")
  assert_eq(
    @AvUtil.media_type_string(@AvUtil.AVMEDIA_TYPE_SUBTITLE),
    "subtitle",
  )
  assert_eq(
    @AvUtil.media_type_string(@AvUtil.AVMEDIA_TYPE_ATTACHMENT),
    "attachment",
  )
  assert_eq(@AvUtil.media_type_string(@AvUtil.AVMEDIA_TYPE_UNKNOWN), "unknown")
  assert_eq(@AvUtil.MediaType::video().name(), "video")
  assert_eq(@AvUtil.MediaType::audio().to_int(), @AvUtil.AVMEDIA_TYPE_AUDIO)

  let stereo = @AvUtil.ChannelLayout::stereo()
  assert_eq(stereo.nb_channels(), 2)
  assert_eq(stereo.describe(), "stereo")
  assert_eq(@AvUtil.ChannelLayout::mono().nb_channels(), 1)
  assert_eq(@AvUtil.ChannelLayout::mono().describe(), "mono")
  assert_eq(@AvUtil.ChannelLayout::layout_5point1().nb_channels(), 6)
  assert_eq(@AvUtil.ChannelLayout::layout_5point1().describe(), "5.1")
  assert_eq(
    @AvUtil.ChannelLayout::default_for(2).to_mask(),
    @AvUtil.AV_CH_LAYOUT_STEREO,
  )
  assert_eq(@AvUtil.ChannelLayout::layout_7point1().nb_channels(), 8)
}

///|
test "AvUtil: Log get/set_level round-trip restores previous" {
  let prev = @AvUtil.get_level()
  @AvUtil.set_level(@AvUtil.AV_LOG_ERROR)
  assert_eq(@AvUtil.get_level(), @AvUtil.AV_LOG_ERROR)
  @AvUtil.set_level(@AvUtil.AV_LOG_QUIET)
  assert_eq(@AvUtil.get_level(), @AvUtil.AV_LOG_QUIET)
  @AvUtil.set_level(prev)
  assert_eq(@AvUtil.get_level(), prev)
}

///|
test "AvUtil: AudioFifo write/peek/read/drain/reset/realloc" {
  let fifo = @AvUtil.AudioFifo::new(@AvUtil.AV_SAMPLE_FMT_S16, 1, 8)
  assert_eq(fifo.size(), 0)
  assert_true(fifo.space() >= 8)
  let payload : Bytes = b"\x01\x00\x02\x00\x03\x00\x04\x00"
  fifo.write_bytes(payload, 4)
  assert_eq(fifo.size(), 4)
  let peeked = fifo.peek_bytes(4)
  assert_eq(peeked, payload)
  assert_eq(fifo.size(), 4)
  fifo.drain(1)
  assert_eq(fifo.size(), 3)
  let rest = fifo.read_bytes(3)
  assert_eq(rest, b"\x02\x00\x03\x00\x04\x00")
  assert_eq(fifo.size(), 0)
  fifo.write_bytes(payload, 4)
  fifo.reset()
  assert_eq(fifo.size(), 0)
  fifo.realloc(16)
  assert_true(fifo.space() >= 16)
  fifo.close()
  fifo.close()
}


///|
test "AvUtil: Frame plane_size and read_plane_into multi-plane YUV420P reuse" {
  let f1 = @AvUtil.Frame::new()
  f1.set_width(8)
  f1.set_height(4)
  f1.set_format(@AvUtil.PIX_FMT_YUV420P)
  f1.get_buffer(0)

  let y_size = f1.plane_size(0)
  let u_size = f1.plane_size(1)
  let v_size = f1.plane_size(2)
  assert_eq(y_size, f1.plane_linesize(0) * 4)
  assert_eq(u_size, f1.plane_linesize(1) * 2)
  assert_eq(v_size, f1.plane_linesize(2) * 2)
  assert_true(y_size >= 32)
  assert_true(u_size >= 8)
  assert_true(v_size >= 8)

  f1.copy_plane_from(0, Bytes::make(y_size, b'\x5A'))
  f1.copy_plane_from(1, Bytes::make(u_size, b'\x80'))
  f1.copy_plane_from(2, Bytes::make(v_size, b'\xC3'))

  // Reuse a single caller-owned FixedArray[Byte] across all 3 planes and a second frame.
  let buf : FixedArray[Byte] = FixedArray::make(y_size, b'\x00')
  let n0 = f1.read_plane_into(0, buf)
  assert_eq(n0, y_size)
  assert_eq(buf[0], b'\x5A')
  assert_eq(buf[y_size - 1], b'\x5A')

  let n1 = f1.read_plane_into(1, buf)
  assert_eq(n1, u_size)
  assert_eq(buf[0], b'\x80')
  assert_eq(buf[u_size - 1], b'\x80')

  let n2 = f1.read_plane_into(2, buf)
  assert_eq(n2, v_size)
  assert_eq(buf[0], b'\xC3')
  assert_eq(buf[v_size - 1], b'\xC3')

  // Second frame reusing the exact same buffer.
  let f2 = @AvUtil.Frame::new()
  f2.set_width(8)
  f2.set_height(4)
  f2.set_format(@AvUtil.PIX_FMT_YUV420P)
  f2.get_buffer(0)
  f2.copy_plane_from(0, Bytes::make(y_size, b'\x22'))
  assert_eq(f2.read_plane_into(0, buf), y_size)
  assert_eq(buf[0], b'\x22')
  assert_eq(buf[y_size - 1], b'\x22')

  // Bounds / invalid-plane / closed-frame error checks.
  let too_small : FixedArray[Byte] = FixedArray::make(y_size - 1, b'\x00')
  let err_small : @FfmpegRuntime.FFmpegError? = try {
    let _ = f1.read_plane_into(0, too_small)
    None
  } catch {
    e => Some(e)
  }
  match err_small {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("undersized dst must raise InvalidArg")
  }

  let err_plane3 : @FfmpegRuntime.FFmpegError? = try {
    let _ = f1.plane_size(3)
    None
  } catch {
    e => Some(e)
  }
  match err_plane3 {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("unallocated plane 3 must raise InvalidArg")
  }

  let err_oob : @FfmpegRuntime.FFmpegError? = try {
    let _ = f1.plane_size(-1)
    None
  } catch {
    e => Some(e)
  }
  match err_oob {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("plane -1 must raise InvalidArg")
  }

  f1.close()
  f2.close()

  let err_closed_sz : @FfmpegRuntime.FFmpegError? = try {
    let _ = f1.plane_size(0)
    None
  } catch {
    e => Some(e)
  }
  match err_closed_sz {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("plane_size on closed frame must raise InvalidArg")
  }

  let err_closed_rd : @FfmpegRuntime.FFmpegError? = try {
    let _ = f1.read_plane_into(0, buf)
    None
  } catch {
    e => Some(e)
  }
  match err_closed_rd {
    Some(e) => assert_eq(e.kind(), @FfmpegRuntime.InvalidArg)
    None => abort("read_plane_into on closed frame must raise InvalidArg")
  }
}

///|
test "frame is_hw_frame and hw_transfer_data errors" {
  let f = @AvUtil.Frame::new()
  assert_false(f.is_hw_frame())
  f.set_width(16)
  f.set_height(16)
  f.set_format(@AvUtil.PIX_FMT_YUV420P)
  f.get_buffer(0)
  assert_false(f.is_hw_frame())

  let dst = @AvUtil.Frame::new()
  let xfer_err : @FfmpegRuntime.FFmpegError? = try {
    @AvUtil.Frame::hw_transfer_data(dst, f)
    None
  } catch {
    e => Some(e)
  }
  assert_true(xfer_err is Some(_))

  f.close()
  dst.close()
  assert_false(f.is_hw_frame())
}

///|
test "frame color metadata and side_data round-trip" {
  let f = @AvUtil.Frame::new()
  f.set_color_range(@AvUtil.AVCOL_RANGE_JPEG)
  f.set_color_primaries(9)
  f.set_color_trc(16)
  f.set_colorspace(9)
  assert_eq(f.color_range(), @AvUtil.AVCOL_RANGE_JPEG)
  assert_eq(f.color_primaries(), 9)
  assert_eq(f.color_trc(), 16)
  assert_eq(f.colorspace(), 9)

  assert_eq(f.side_data_types().length(), 0)
  assert_true(f.side_data(@AvUtil.AV_FRAME_DATA_DISPLAYMATRIX) is None)

  let dm = Bytes::make(36, b'M')
  let cll = Bytes::from_array([b'A', b'B', b'C', b'D'])
  f.add_side_data(@AvUtil.AV_FRAME_DATA_DISPLAYMATRIX, dm)
  f.add_side_data(@AvUtil.AV_FRAME_DATA_CONTENT_LIGHT_LEVEL, cll)
  let types = f.side_data_types()
  assert_eq(types.length(), 2)
  assert_eq(f.side_data(@AvUtil.AV_FRAME_DATA_DISPLAYMATRIX), Some(dm))
  assert_eq(f.side_data(@AvUtil.AV_FRAME_DATA_CONTENT_LIGHT_LEVEL), Some(cll))

  let cll2 = Bytes::from_array([b'W', b'X', b'Y', b'Z'])
  f.add_side_data(@AvUtil.AV_FRAME_DATA_CONTENT_LIGHT_LEVEL, cll2)
  assert_eq(f.side_data(@AvUtil.AV_FRAME_DATA_CONTENT_LIGHT_LEVEL), Some(cll2))

  f.close()
  assert_eq(f.side_data_types().length(), 0)
  assert_true(f.side_data(@AvUtil.AV_FRAME_DATA_DISPLAYMATRIX) is None)
}
