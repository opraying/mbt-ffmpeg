///|
/// End-to-end cross-module pipeline (native + js).
///
/// Video: synthetic YUV420P `AvUtil.Frame` → `AvFilter` `hflip` (via
/// `FilterGraph::video_pipeline`) → `SwScale` resize → MPEG-4 encode →
/// in-memory mux (`open_output_bytes`) → demux (`open_input_bytes`) →
/// decode → dimension / luma checks.
///
/// Audio: synthetic PCM S16 → `SwResample` 44.1 kHz mono → 48 kHz stereo
/// → `pcm_s16le` encode → WAV in-memory mux → demux → decode → energy
/// check.
///
/// Together this exercises all six FFmpeg libraries: `AvUtil`, `AvCodec`,
/// `AvFormat`, `SwScale`, `SwResample`, `AvFilter`.
///
/// On the JS target without `wasm/bridge.mjs`, C-backed steps raise
/// `FFmpegError::not_initialized`; `main` and the tests treat that as
/// the documented skip path.

///|
pub(all) struct VideoReport {
  src_width : Int32
  src_height : Int32
  filter_desc : String
  filtered_width : Int32
  filtered_height : Int32
  scaled_width : Int32
  scaled_height : Int32
  decoded_width : Int32
  decoded_height : Int32
  decoded_frames : Int32
  encoded_packets : Int32
  muxed_bytes : Int32
  mean_y : Int32
}

///|
pub(all) struct AudioReport {
  in_rate : Int32
  out_rate : Int32
  in_channels : Int32
  out_channels : Int32
  decoded_samples : Int32
  decoded_rate : Int32
  muxed_bytes : Int32
  has_energy : Bool
}

///|
pub(all) struct PcmReport {
  samples : Int32
  sample_rate : Int32
}

///|
fn expect_encoder(name : String) -> @AvCodec.Codec {
  match @AvCodec.find_encoder_by_name(@utf8.encode(name)) {
    Some(codec) => codec
    None => abort("expected encoder for \{name}")
  }
}

///|
fn expect_decoder(name : String) -> @AvCodec.Codec {
  match @AvCodec.find_decoder_by_name(@utf8.encode(name)) {
    Some(codec) => codec
    None => abort("expected decoder for \{name}")
  }
}

///|
fn fill_yuv420p(
  frame : @AvUtil.Frame,
  y : Byte,
  u : Byte,
  v : Byte,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let w = frame.width().to_int()
  let h = frame.height().to_int()
  frame.copy_plane_from(0, Bytes::make(w * h, y))
  let cw = (w + 1) / 2
  let ch = (h + 1) / 2
  frame.copy_plane_from(1, Bytes::make(cw * ch, u))
  frame.copy_plane_from(2, Bytes::make(cw * ch, v))
}

///|
fn mean_luma(frame : @AvUtil.Frame) -> Int32 {
  let w = frame.width().to_int()
  let h = frame.height().to_int()
  let stride = frame.plane_linesize(0).to_int()
  if w <= 0 || h <= 0 || stride <= 0 {
    return 0
  }
  let length = stride * h
  match frame.plane_bytes(0, length) {
    None => 0
    Some(buf) => {
      let mut sum = 0
      let mut count = 0
      for row in 0..<h {
        for x in 0..<w {
          sum = sum + buf[row * stride + x].to_int()
          count = count + 1
        }
      }
      if count == 0 {
        0
      } else {
        sum / count
      }
    }
  }
}

///|
fn square_s16(n : Int32, amp : Int32) -> Bytes {
  Bytes::makei(n.to_int() * 2, fn(i) {
    let sample = if i / 2 % 8 < 4 { amp } else { 0 - amp }
    let u = sample & 0xFFFF
    if i % 2 == 0 {
      (u & 0xFF).to_byte()
    } else {
      ((u >> 8) & 0xFF).to_byte()
    }
  })
}

///|
fn s16_has_energy(buf : Bytes, n : Int32) -> Bool {
  for i in 0..<n {
    let lo = buf[i * 2].to_int()
    let hi = buf[i * 2 + 1].to_int()
    let u = lo | (hi << 8)
    let s = if u >= 32768 { u - 65536 } else { u }
    if s != 0 {
      return true
    }
  }
  false
}

///|
fn drain_encode(
  enc : @AvCodec.CodecContext,
  mux : @AvFormat.FormatOutputContext,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  let mut n = 0
  while true {
    match enc.receive_packet() {
      @AvCodec.ReceivePacketOutcome::Packet(pkt) => {
        pkt.set_stream_index(0)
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
fn open_mpeg4_mux() -> @AvFormat.FormatOutputContext raise @FfmpegRuntime.FFmpegError {
  // Pipeline smoke uses MPEG-TS. MP4 / Matroska (MKV) video muxing is
  // covered by AvFormat tests (`set_stream_video` + `copy_codec_parameters`).
  let mux = @AvFormat.open_output_bytes("mpegts")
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
  mux.write_header()
  mux
}

///|
/// `buffer` → `hflip` → `buffersink` via `AvFilter::FilterGraph::video_pipeline`.
fn hflip_frame(
  src : @AvUtil.Frame,
) -> @AvUtil.Frame raise @FfmpegRuntime.FFmpegError {
  let w = src.width()
  let h = src.height()
  let pipe = @AvFilter.FilterGraph::video_pipeline(
    w,
    h,
    @AvFilter.PIX_FMT_YUV420P,
    @AvUtil.Rational::new(1L, 25L),
    "hflip",
  )
  pipe.add_frame(src)
  let dst = @AvUtil.Frame::new()
  match pipe.get_frame(dst) {
    @AvFilter.ReceiveFrameOutcome::Ready => {
      pipe.flush()
      pipe.close()
      dst
    }
    @AvFilter.ReceiveFrameOutcome::Eagain => {
      pipe.close()
      dst.close()
      abort("AvFilter hflip returned EAGAIN")
    }
    @AvFilter.ReceiveFrameOutcome::Eof => {
      pipe.close()
      dst.close()
      abort("AvFilter hflip returned EOF")
    }
  }
}

///|
/// Full video path used by `main` and `moon test`.
pub fn run_video_pipeline() -> VideoReport raise @FfmpegRuntime.FFmpegError {
  let src_w : Int32 = 80
  let src_h : Int32 = 60
  let dst_w : Int32 = 160
  let dst_h : Int32 = 120
  let filter_desc = "hflip"
  let src = @AvUtil.Frame::new()
  src.set_width(src_w)
  src.set_height(src_h)
  src.set_format(@AvUtil.PIX_FMT_YUV420P)
  src.get_buffer(0)
  fill_yuv420p(src, b'\xC8', b'\x80', b'\x80')

  let filtered = hflip_frame(src)
  if filtered.width() != src_w || filtered.height() != src_h {
    abort(
      "AvFilter \{filter_desc} output \{filtered.width()}x\{filtered.height()} != \{src_w}x\{src_h}",
    )
  }

  let sws = @SwScale.get_context(
    src_w,
    src_h,
    @SwScale.AV_PIX_FMT_YUV420P,
    dst_w,
    dst_h,
    @SwScale.AV_PIX_FMT_YUV420P,
    @SwScale.SWS_BILINEAR,
  )
  let scaled = @AvUtil.Frame::new()
  scaled.set_width(dst_w)
  scaled.set_height(dst_h)
  scaled.set_format(@AvUtil.PIX_FMT_YUV420P)
  scaled.get_buffer(0)
  sws.scale(filtered, scaled)
  if scaled.width() != dst_w || scaled.height() != dst_h {
    abort(
      "SwScale output \{scaled.width()}x\{scaled.height()} != \{dst_w}x\{dst_h}",
    )
  }

  let enc_codec = expect_encoder("mpeg4")
  let enc = @AvCodec.CodecContext::new(enc_codec)
  enc.set_width(dst_w)
  enc.set_height(dst_h)
  enc.set_pix_fmt(@AvUtil.PIX_FMT_YUV420P)
  enc.set_time_base(@AvUtil.Rational::new(1L, 25L))
  enc.set_bit_rate(400_000L)
  enc.set_gop_size(8)
  enc.set_max_b_frames(0)
  @AvCodec.open_encoder(enc, enc_codec)

  let mux = open_mpeg4_mux()
  let mut encoded = 0
  for i in 0..<8 {
    let frame = enc.new_frame(0)
    fill_yuv420p(frame, b'\xC8', b'\x80', b'\x80')
    @AvCodec.set_frame_pts(frame, i.to_int64())
    enc.send_frame(Some(frame))
    encoded = encoded + drain_encode(enc, mux)
    frame.close()
  }
  enc.send_frame(None)
  encoded = encoded + drain_encode(enc, mux)
  mux.write_trailer()
  let muxed = mux.finalize()
  if muxed.length() <= 0 {
    abort("MPEG-4 mux produced an empty buffer")
  }
  if encoded <= 0 {
    abort("MPEG-4 encoder produced no packets")
  }

  let demux = @AvFormat.open_input_bytes(muxed, format_hint="mpegts")
  let codec_id = match demux.stream_codec_id(0) {
    Some(id) => id
    None => @AvCodec.AV_CODEC_ID_MPEG4
  }
  let dec_codec = match @AvCodec.find_decoder(codec_id) {
    Some(c) => c
    None => expect_decoder("mpeg4")
  }
  let dec = @AvCodec.CodecContext::new(dec_codec)
  dec.set_width(dst_w)
  dec.set_height(dst_h)
  dec.set_pix_fmt(@AvUtil.PIX_FMT_YUV420P)
  dec.open(dec_codec)

  let mut decoded_frames = 0
  let mut decoded_w : Int32 = 0
  let mut decoded_h : Int32 = 0
  let mut luma = 0
  let mut eof = false
  while !eof {
    match demux.read_packet() {
      Some(pkt) => {
        dec.send_packet(Some(pkt))
        while true {
          match dec.receive_frame_outcome() {
            @AvCodec.ReceiveOutcome::Frame(out) => {
              decoded_frames = decoded_frames + 1
              decoded_w = out.width()
              decoded_h = out.height()
              luma = mean_luma(out)
              out.close()
            }
            @AvCodec.ReceiveOutcome::Eagain => break
            @AvCodec.ReceiveOutcome::Eof => break
          }
        }
        pkt.close()
      }
      None => eof = true
    }
  }
  dec.send_packet(None)
  while true {
    match dec.receive_frame_outcome() {
      @AvCodec.ReceiveOutcome::Frame(out) => {
        decoded_frames = decoded_frames + 1
        decoded_w = out.width()
        decoded_h = out.height()
        luma = mean_luma(out)
        out.close()
      }
      @AvCodec.ReceiveOutcome::Eagain => continue
      @AvCodec.ReceiveOutcome::Eof => break
    }
  }

  src.close()
  filtered.close()
  scaled.close()
  sws.close()
  enc.close()
  dec.close()
  demux.close()

  {
    src_width: src_w,
    src_height: src_h,
    filter_desc,
    filtered_width: src_w,
    filtered_height: src_h,
    scaled_width: dst_w,
    scaled_height: dst_h,
    decoded_width: decoded_w,
    decoded_height: decoded_h,
    decoded_frames,
    encoded_packets: encoded,
    muxed_bytes: muxed.length(),
    mean_y: luma,
  }
}

///|
fn collect_resampled(
  swr : @SwResample.Context,
  src : @AvUtil.Frame,
) -> Array[@AvUtil.Frame] raise @FfmpegRuntime.FFmpegError {
  let out : Array[@AvUtil.Frame] = []
  match swr.convert(src) {
    Some(frame) => out.push(frame)
    None => ()
  }
  for _ in 0..<16 {
    let flushed = @AvUtil.Frame::new()
    swr.flush(flushed)
    if flushed.nb_samples() <= 0 {
      flushed.close()
      break
    }
    out.push(flushed)
  }
  out
}

///|
/// Full audio path used by `main` and `moon test`.
pub fn run_audio_pipeline() -> AudioReport raise @FfmpegRuntime.FFmpegError {
  let in_rate : Int32 = 44100
  let out_rate : Int32 = 48000
  let n_in : Int32 = 1024
  let src = @SwResample.alloc_audio_frame(
    n_in,
    @SwResample.SAMPLE_FMT_S16,
    in_rate,
    @SwResample.CHANNEL_LAYOUT_MONO,
  )
  src.copy_plane_from(0, square_s16(n_in, 16000))

  let swr = @SwResample.open(
    @SwResample.Params::new(
      @SwResample.CHANNEL_LAYOUT_MONO,
      @SwResample.SAMPLE_FMT_S16,
      in_rate,
      @SwResample.CHANNEL_LAYOUT_STEREO,
      @SwResample.SAMPLE_FMT_S16,
      out_rate,
    ),
  )
  let resampled = collect_resampled(swr, src)
  if resampled.length() <= 0 {
    abort("SwResample produced no output frames")
  }

  let enc_codec = expect_encoder("pcm_s16le")
  let enc = @AvCodec.CodecContext::new(enc_codec)
  enc.set_sample_rate(out_rate)
  enc.set_channels(2)
  enc.set_sample_fmt(@AvCodec.SAMPLE_FMT_S16)
  enc.set_channel_layout(@AvCodec.CHANNEL_LAYOUT_STEREO)
  enc.set_bit_rate(out_rate.to_int64() * 16L * 2L)
  enc.set_time_base(@AvUtil.Rational::new(1L, out_rate.to_int64()))
  @AvCodec.open_encoder(enc, enc_codec)

  let mux = @AvFormat.open_output_bytes("wav")
  let idx = mux.add_stream(@AvCodec.AV_CODEC_ID_PCM_S16LE)
  mux.set_stream_audio(idx, out_rate, 2)
  mux.set_stream_time_base(idx, @AvUtil.Rational::new(1L, out_rate.to_int64()))
  mux.write_header()

  let mut pts = 0L
  for frame in resampled {
    @AvCodec.set_frame_pts(frame, pts)
    pts = pts + frame.nb_samples().to_int64()
    enc.send_frame(Some(frame))
    ignore(drain_encode(enc, mux))
    frame.close()
  }
  enc.send_frame(None)
  ignore(drain_encode(enc, mux))
  mux.write_trailer()
  let muxed = mux.finalize()
  if muxed.length() <= 0 {
    abort("WAV mux produced an empty buffer")
  }

  let demux = @AvFormat.open_input_bytes(muxed, format_hint="wav")
  if demux.stream_count() != 1 {
    abort("WAV demux stream_count=\{demux.stream_count()}")
  }
  match demux.stream_codec_name(0) {
    Some("pcm_s16le") => ()
    Some(name) => abort("WAV demux codec=\{name}")
    None => abort("WAV demux has no codec name")
  }
  let dec_codec = expect_decoder("pcm_s16le")
  let dec = @AvCodec.CodecContext::new(dec_codec)
  dec.set_sample_rate(out_rate)
  dec.set_channels(2)
  dec.open(dec_codec)

  let mut decoded_samples : Int32 = 0
  let mut decoded_rate : Int32 = 0
  let mut energy = false
  let mut eof = false
  while !eof {
    match demux.read_packet() {
      Some(pkt) => {
        dec.send_packet(Some(pkt))
        while true {
          match dec.receive_frame_outcome() {
            @AvCodec.ReceiveOutcome::Frame(out) => {
              decoded_samples = decoded_samples + out.nb_samples()
              decoded_rate = out.sample_rate()
              let nbytes = @SwResample.pcm_buffer_size(
                @SwResample.SAMPLE_FMT_S16,
                out.nb_samples(),
                2,
              )
              match out.plane_bytes(0, nbytes) {
                Some(pcm) =>
                  if s16_has_energy(pcm, out.nb_samples().to_int() * 2) {
                    energy = true
                  }
                None => ()
              }
              out.close()
            }
            @AvCodec.ReceiveOutcome::Eagain => break
            @AvCodec.ReceiveOutcome::Eof => break
          }
        }
        pkt.close()
      }
      None => eof = true
    }
  }
  dec.send_packet(None)
  while true {
    match dec.receive_frame_outcome() {
      @AvCodec.ReceiveOutcome::Frame(out) => {
        decoded_samples = decoded_samples + out.nb_samples()
        decoded_rate = out.sample_rate()
        out.close()
      }
      @AvCodec.ReceiveOutcome::Eagain => continue
      @AvCodec.ReceiveOutcome::Eof => break
    }
  }

  src.close()
  swr.close()
  enc.close()
  dec.close()
  demux.close()

  {
    in_rate,
    out_rate,
    in_channels: 1,
    out_channels: 2,
    decoded_samples,
    decoded_rate,
    muxed_bytes: muxed.length(),
    has_energy: energy,
  }
}

///|
/// PCM encode→decode without mux/resample: works on native and on JS
/// without the Wasm bridge (`pcm_s16le` is a pure-JS passthrough).
pub fn run_pcm_passthrough() -> PcmReport raise @FfmpegRuntime.FFmpegError {
  let rate : Int32 = 44100
  let n : Int32 = 256
  let enc_codec = expect_encoder("pcm_s16le")
  let enc = @AvCodec.CodecContext::new(enc_codec)
  enc.set_sample_rate(rate)
  enc.set_channels(1)
  enc.set_sample_fmt(@AvCodec.SAMPLE_FMT_S16)
  enc.open_encoder(enc_codec)
  let frame = enc.new_frame(n)
  frame.copy_plane_from(0, square_s16(n, 12000))
  enc.send_frame(Some(frame))
  let pkt = match enc.receive_packet() {
    @AvCodec.ReceivePacketOutcome::Packet(p) => p
    @AvCodec.ReceivePacketOutcome::Eagain =>
      abort("pcm encoder must emit a packet")
    @AvCodec.ReceivePacketOutcome::Eof =>
      abort("pcm encoder must emit a packet")
  }
  let dec_codec = expect_decoder("pcm_s16le")
  let dec = @AvCodec.CodecContext::new(dec_codec)
  dec.set_sample_rate(rate)
  dec.set_channels(1)
  dec.open(dec_codec)
  dec.send_packet(Some(pkt))
  let samples = match dec.receive_frame_outcome() {
    @AvCodec.ReceiveOutcome::Frame(out) => {
      let n = out.nb_samples()
      out.close()
      n
    }
    @AvCodec.ReceiveOutcome::Eagain => abort("pcm packet must decode")
    @AvCodec.ReceiveOutcome::Eof => abort("pcm packet must decode")
  }
  frame.close()
  pkt.close()
  enc.close()
  dec.close()
  { samples, sample_rate: rate, }
}

///|
fn skip_c_backend(err : @FfmpegRuntime.FFmpegError) -> Bool {
  err.kind() == @FfmpegRuntime.NotInitialized &&
  @FfmpegRuntime.backend_name() == "js-wasm"
}

///|
fn expect_skip_or(err : @FfmpegRuntime.FFmpegError, what : String) -> Unit {
  if skip_c_backend(err) {
    if @FfmpegRuntime.is_wasm_ready() {
      abort("\{what}: NotInitialized despite wasm_ready")
    }
  } else {
    abort("\{what} failed: \{err}")
  }
}

///|
test "pipeline: linked versions are advertised" {
  let backend = @FfmpegRuntime.backend_name()
  assert_true(backend == "native" || backend == "js-wasm")
  if backend == "native" {
    assert_true(@AvUtil.version_major() >= 56U)
    assert_true(@AvCodec.version_major() >= 58U)
    assert_true(@AvFormat.version_major() >= 58U)
    assert_true(@SwScale.version_major() >= 5U)
    // Ubuntu 24.04 / FFmpeg 6.1 ships libswresample 4.x.
    assert_true(@SwResample.version_major() >= 4U)
    // libavfilter majors: 9 (FFmpeg 6.1) … 12+ (FFmpeg 9.x).
    assert_true(@AvFilter.version_major() >= 8U)
  }
}

///|
test "pipeline: video YUV420P -> AvFilter hflip -> SwScale -> MPEG-4 mux/demux" {
  let r : VideoReport? = Some(run_video_pipeline()) catch {
    e => {
      expect_skip_or(e, "video pipeline")
      None
    }
  }
  match r {
    None => ()
    Some(r) => {
      assert_eq(r.src_width, 80)
      assert_eq(r.src_height, 60)
      assert_eq(r.filter_desc, "hflip")
      assert_eq(r.filtered_width, 80)
      assert_eq(r.filtered_height, 60)
      assert_eq(r.scaled_width, 160)
      assert_eq(r.scaled_height, 120)
      assert_eq(r.decoded_width, 160)
      assert_eq(r.decoded_height, 120)
      assert_true(r.decoded_frames > 0)
      assert_true(r.encoded_packets > 0)
      assert_true(r.muxed_bytes > 0)
      // Source luma is 200; MPEG-4 is lossy but must stay a bright grey.
      assert_true(r.mean_y > 100)
      assert_true(r.mean_y < 240)
    }
  }
}

///|
test "pipeline: audio S16 44.1k mono -> SwResample 48k stereo -> WAV" {
  let r : AudioReport? = Some(run_audio_pipeline()) catch {
    e => {
      expect_skip_or(e, "audio pipeline")
      None
    }
  }
  match r {
    None => ()
    Some(r) => {
      assert_eq(r.in_rate, 44100)
      assert_eq(r.out_rate, 48000)
      assert_eq(r.in_channels, 1)
      assert_eq(r.out_channels, 2)
      assert_eq(r.decoded_rate, 48000)
      assert_true(r.decoded_samples > 0)
      assert_true(r.muxed_bytes > 0)
      assert_true(r.has_energy)
    }
  }
}

///|
test "pipeline: pcm_s16le encode/decode passthrough" {
  let r = run_pcm_passthrough()
  assert_true(r.samples > 0)
  assert_eq(r.sample_rate, 44100)
}
