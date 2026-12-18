///|
/// Unified end-to-end media pipeline ("mini studio"): native + js.
///
/// Stage 1  runtime + capability probe (backend, all 7 libav* versions,
///          codec / filter / bitstream-filter / hw-device / device lookup).
/// Stage 2  video: 8 synthetic YUV420P 80x60 frames -> AvFilter
///          (buffer -> hflip -> buffersink) -> SwScale 80x60 -> 160x120
///          (full-frame scale and two-slice scale_slice) -> MPEG-4
///          encode -> in-memory mux with AvUtil.Dictionary container and
///          stream metadata -> demux + media inspection -> null
///          BitstreamFilter -> MPEG-4 decode -> zero-copy
///          Frame::plane_size + Frame::read_plane_into into ONE reused
///          FixedArray[Byte] -> mean luma check.
/// Stage 3  audio: 44.1 kHz mono PCM -> SwResample 48 kHz stereo ->
///          AudioFifo re-chunking (1024-sample encoder frames) ->
///          pcm_s16le encode -> WAV mux with metadata -> demux + probe ->
///          decode -> energy check.
/// Stage 4  pure-JS PCM passthrough, which also works on --target js
///          without the Wasm bridge.
/// Optional: moon run examples/pipeline --target native -- file.wav
/// also opens that media file and lists its streams (ffprobe-style).
///
/// On the JS target without wasm/bridge.mjs, C-backed steps raise
/// FFmpegError::not_initialized; main and the tests treat that as
/// the documented skip path.

///|
pub(all) struct ProbeReport {
  hw_types : Array[String]
  input_video_devices : Int32
  input_audio_devices : Int32
  output_video_devices : Int32
  output_audio_devices : Int32
  mpeg4_encoder : Bool
  mpeg4_decoder : Bool
  pcm_encoder : Bool
  hflip_filter : Bool
  null_bsf : Bool
  h264_bsf : Bool
}

///|
pub(all) struct VideoReport {
  src_width : Int32
  src_height : Int32
  filter_desc : String
  filtered_width : Int32
  filtered_height : Int32
  scaled_width : Int32
  scaled_height : Int32
  slice_mean_y : Int32
  decoded_width : Int32
  decoded_height : Int32
  decoded_frames : Int32
  encoded_packets : Int32
  bsf_packets : Int32
  muxed_bytes : Int32
  container : String
  title : String
  stream_title : String
  zero_copy_reads : Int32
  mean_y : Int32
}

///|
pub(all) struct AudioReport {
  in_rate : Int32
  out_rate : Int32
  in_channels : Int32
  out_channels : Int32
  fifo_chunks : Int32
  decoded_samples : Int32
  decoded_rate : Int32
  muxed_bytes : Int32
  title : String
  has_energy : Bool
}

///|
pub(all) struct PcmReport {
  samples : Int32
  sample_rate : Int32
}

///|
pub(all) struct FileProbeReport {
  format : String
  streams : Int32
  lines : Array[String]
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
/// Reusable destination for zero-copy plane reads.
struct PlaneReader {
  mut buf : FixedArray[Byte]
}

///|
/// Mean of the visible width luma samples per row over height rows,
/// read straight into the reusable buffer (no per-frame Bytes allocation).
fn PlaneReader::mean_luma(
  self : PlaneReader,
  frame : @AvUtil.Frame,
) -> Int32 raise @FfmpegRuntime.FFmpegError {
  let w = frame.width().to_int()
  let h = frame.height().to_int()
  let stride = frame.plane_linesize(0).to_int()
  if w <= 0 || h <= 0 || stride <= 0 {
    return 0
  }
  let size = frame.plane_size(0)
  if self.buf.length() < size {
    self.buf = FixedArray::make(size, b'\x00')
  }
  let n = frame.read_plane_into(0, self.buf)
  let mut sum = 0
  let mut count = 0
  for row in 0..<h {
    for x in 0..<w {
      let idx = row * stride + x
      if idx < n {
        sum = sum + self.buf[idx].to_int()
        count = count + 1
      }
    }
  }
  if count == 0 {
    0
  } else {
    sum / count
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
/// Stage 1: capability probe. Looks up the components this example needs
/// so an application can adapt to trimmed (FFMPEG_PROFILE) builds.
pub fn run_capability_probe() -> ProbeReport {
  let hw_types = @AvUtil.list_hw_device_types().map(fn(t) {
    @AvUtil.hwdevice_get_type_name(t)
  })
  @AvDevice.register_all()
  {
    hw_types,
    input_video_devices: @AvDevice.input_video_devices().length(),
    input_audio_devices: @AvDevice.input_audio_devices().length(),
    output_video_devices: @AvDevice.output_video_devices().length(),
    output_audio_devices: @AvDevice.output_audio_devices().length(),
    mpeg4_encoder: @AvCodec.encoder_exists(@utf8.encode("mpeg4")),
    mpeg4_decoder: @AvCodec.decoder_exists(@utf8.encode("mpeg4")),
    pcm_encoder: @AvCodec.encoder_exists(@utf8.encode("pcm_s16le")),
    hflip_filter: @AvFilter.Filter::find_by_name("hflip") is Some(_),
    null_bsf: @AvCodec.BitstreamFilter::exists("null"),
    h264_bsf: @AvCodec.BitstreamFilter::exists("h264_mp4toannexb"),
  }
}

///|
/// Optional ffprobe-style inspection of a media file (native paths).
pub fn probe_media_file(
  path : String,
) -> FileProbeReport raise @FfmpegRuntime.FFmpegError {
  let ctx = @AvFormat.open_input(@utf8.encode(path))
  let n = ctx.stream_count()
  let lines : Array[String] = []
  for i in 0..<n {
    let name = match ctx.stream_codec_name(i) {
      Some(s) => s
      None => "?"
    }
    let dur = match ctx.stream_duration(i) {
      Some(d) => "\{d}"
      None => "unknown"
    }
    lines.push("stream[\{i}] codec=\{name} duration_us=\{dur}")
  }
  let format = match ctx.format_name() {
    Some(f) => f
    None => "?"
  }
  match ctx.duration() {
    Some(d) => lines.push("duration_us=\{d}")
    None => lines.push("duration_us=unknown")
  }
  ctx.close()
  // Idempotent: a second close and post-close probes must be harmless.
  ctx.close()
  { format, streams: n, lines, }
}

///|
fn drain_encode_collect(
  enc : @AvCodec.CodecContext,
  out : Array[@AvCodec.Packet],
) -> Unit raise @FfmpegRuntime.FFmpegError {
  while true {
    match enc.receive_packet() {
      @AvCodec.ReceivePacketOutcome::Packet(pkt) => {
        pkt.set_stream_index(0)
        out.push(pkt)
      }
      @AvCodec.ReceivePacketOutcome::Eagain => break
      @AvCodec.ReceivePacketOutcome::Eof => break
    }
  }
}

///|
struct PtsCounter {
  mut val : Int64
}

///|
let audio_mux_pts : PtsCounter = { val: 0L, }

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
        // pcm encoders leave pts unset; stamp monotonically so muxers
        // (WAV on FFmpeg 7.x warns about unset timestamps) get valid ts.
        if pkt.pts() == @AvUtil.AV_NOPTS_VALUE {
          pkt.set_pts(audio_mux_pts.val)
          pkt.set_dts(audio_mux_pts.val)
        }
        if pkt.duration() > 0 {
          audio_mux_pts.val = pkt.pts() + pkt.duration()
        }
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
/// Persistent buffer -> hflip -> buffersink graph reused for every frame.
fn hflip_into(
  pipe : @AvFilter.VideoFilterGraph,
  src : @AvUtil.Frame,
  dst : @AvUtil.Frame,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  pipe.add_frame(src)
  match pipe.get_frame(dst) {
    @AvFilter.ReceiveFrameOutcome::Ready => ()
    @AvFilter.ReceiveFrameOutcome::Eagain =>
      abort("AvFilter hflip returned EAGAIN")
    @AvFilter.ReceiveFrameOutcome::Eof => abort("AvFilter hflip returned EOF")
  }
}

///|
fn new_video_frame(
  w : Int32,
  h : Int32,
) -> @AvUtil.Frame raise @FfmpegRuntime.FFmpegError {
  let f = @AvUtil.Frame::new()
  f.set_width(w)
  f.set_height(h)
  f.set_format(@AvUtil.PIX_FMT_YUV420P)
  f.get_buffer(0)
  f
}

///|
/// Stage 2: full video path used by main and moon test.
pub fn run_video_pipeline() -> VideoReport raise @FfmpegRuntime.FFmpegError {
  let src_w : Int32 = 80
  let src_h : Int32 = 60
  let dst_w : Int32 = 160
  let dst_h : Int32 = 120
  let filter_desc = "hflip"
  let frame_count = 8

  let pipe = @AvFilter.FilterGraph::video_pipeline(
    src_w,
    src_h,
    @AvFilter.PIX_FMT_YUV420P,
    @AvUtil.Rational::new(1L, 25L),
    filter_desc,
  )
  let sws = @SwScale.get_context(
    src_w,
    src_h,
    @SwScale.AV_PIX_FMT_YUV420P,
    dst_w,
    dst_h,
    @SwScale.AV_PIX_FMT_YUV420P,
    @SwScale.SWS_BILINEAR,
  )
  // sws_scale slice state must not leak into full-frame scaling, so the
  // slice check uses its own scaler context.
  let sws_slice = @SwScale.get_context(
    src_w,
    src_h,
    @SwScale.AV_PIX_FMT_YUV420P,
    dst_w,
    dst_h,
    @SwScale.AV_PIX_FMT_YUV420P,
    @SwScale.SWS_BILINEAR,
  )
  let reader : PlaneReader = { buf: FixedArray::make(0, b'\x00'), }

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

  // Generate -> filter -> scale each frame, then encode the scaled frame.
  let packets : Array[@AvCodec.Packet] = []
  let mut filtered_w : Int32 = 0
  let mut filtered_h : Int32 = 0
  let mut scaled_w : Int32 = 0
  let mut scaled_h : Int32 = 0
  let mut slice_mean_y = 0
  for i in 0..<frame_count {
    // Left half dark (Y=60), right half bright (Y=200): after hflip the
    // bright half moves to the left, so the filter really changes pixels.
    let src = new_video_frame(src_w, src_h)
    // Row-stride aware: libav aligns linesize (96 for width 80).
    let ls = src.plane_linesize(0).to_int()
    let plane = Bytes::makei(src.plane_size(0), fn(k) {
      if k % ls >= src_w.to_int() / 2 && k % ls < src_w.to_int() {
        b'\xC8'
      } else {
        b'\x3C'
      }
    })
    src.copy_plane_from(0, plane)
    let cw = (src_w.to_int() + 1) / 2
    let ch = (src_h.to_int() + 1) / 2
    src.copy_plane_from(1, Bytes::make(cw * ch, b'\x80'))
    src.copy_plane_from(2, Bytes::make(cw * ch, b'\x80'))

    let filtered = @AvUtil.Frame::new()
    hflip_into(pipe, src, filtered)
    filtered_w = filtered.width()
    filtered_h = filtered.height()

    let scaled = new_video_frame(dst_w, dst_h)
    if i == 0 {
      // Verify slice scaling: top half then bottom half of the source.
      let sliced = new_video_frame(dst_w, dst_h)
      sws_slice.scale_slice(filtered, 0, src_h / 2, sliced)
      sws_slice.scale_slice(filtered, src_h / 2, src_h - src_h / 2, sliced)
      slice_mean_y = reader.mean_luma(sliced)
      sliced.close()
    }
    sws.scale(filtered, scaled)
    scaled_w = scaled.width()
    scaled_h = scaled.height()
    @AvCodec.set_frame_pts(scaled, i.to_int64())
    enc.send_frame(Some(scaled))
    drain_encode_collect(enc, packets)
    scaled.close()
    filtered.close()
    src.close()
  }
  enc.send_frame(None)
  drain_encode_collect(enc, packets)
  pipe.flush()
  if packets.length() <= 0 {
    abort("MPEG-4 encoder produced no packets")
  }

  // Mux to memory. Matroska stores container and stream metadata on
  // every supported FFmpeg version (MP4 drops stream titles before 8.x).
  let mux = @AvFormat.open_output_bytes("matroska")
  let idx = mux.add_stream(@AvCodec.AV_CODEC_ID_MPEG4)
  mux.copy_stream_parameters_from_context(idx, enc)
  mux.set_stream_time_base(idx, @AvUtil.Rational::new(1L, 25L))
  let container_meta = @AvUtil.Dictionary::new()
  container_meta.set("title", "mbt-ffmpeg pipeline")
  mux.set_metadata_dict(container_meta)
  let stream_meta = @AvUtil.Dictionary::new()
  stream_meta.set("title", "video-track")
  mux.set_stream_metadata_dict(idx, stream_meta)
  mux.write_header()
  for pkt in packets {
    mux.write_packet(pkt)
    pkt.close()
  }
  mux.write_trailer()
  let muxed = mux.finalize()
  mux.close()
  container_meta.close()
  stream_meta.close()
  if muxed.length() <= 0 {
    abort("MPEG-4 mux produced an empty buffer")
  }

  // Demux + inspect.
  let demux = @AvFormat.open_input_bytes(muxed, format_hint="matroska")
  let container = match demux.format_name() {
    Some(f) => f
    None => "?"
  }
  let cmeta = demux.metadata()
  let title = match cmeta.get("title") {
    Some(t) => t
    None => ""
  }
  cmeta.close()
  let smeta = demux.stream_metadata(0)
  let stream_title = match demux.stream_metadata_get(0, "title") {
    Some(t) => t
    None =>
      match smeta.get("name") {
        Some(t) => t
        None => ""
      }
  }
  smeta.close()
  if demux.stream_count() < 1 {
    abort("Matroska demux found no streams")
  }
  match demux.stream_width(0) {
    Some(w) => if w != dst_w { abort("Matroska stream width \{w} != \{dst_w}") }
    None => ()
  }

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

  // null bitstream filter between demux and decode.
  let bsf = @AvCodec.BitstreamFilter::new("null")
  let params = dec.parameters_from_context()
  bsf.set_input_parameters(params)
  bsf.init()

  let mut decoded_frames = 0
  let mut decoded_w : Int32 = 0
  let mut decoded_h : Int32 = 0
  let mut luma = 0
  let mut zero_copy_reads = 0
  let mut bsf_packets = 0

  let mut eof = false
  let filtered_packets : Array[@AvCodec.Packet] = []
  while !eof {
    match demux.read_packet() {
      Some(pkt) => {
        if pkt.stream_index() == 0 {
          bsf.send_packet(pkt)
          while true {
            match bsf.receive_packet() {
              @AvCodec.ReceivePacketOutcome::Packet(fp) => {
                bsf_packets = bsf_packets + 1
                filtered_packets.push(fp)
              }
              @AvCodec.ReceivePacketOutcome::Eagain => break
              @AvCodec.ReceivePacketOutcome::Eof => break
            }
          }
        }
        pkt.close()
      }
      None => eof = true
    }
  }
  bsf.flush()
  while true {
    match bsf.receive_packet() {
      @AvCodec.ReceivePacketOutcome::Packet(fp) => {
        bsf_packets = bsf_packets + 1
        filtered_packets.push(fp)
      }
      @AvCodec.ReceivePacketOutcome::Eagain => break
      @AvCodec.ReceivePacketOutcome::Eof => break
    }
  }

  for fp in filtered_packets {
    dec.send_packet(Some(fp))
    while true {
      match dec.receive_frame_outcome() {
        @AvCodec.ReceiveOutcome::Frame(out) => {
          decoded_frames = decoded_frames + 1
          decoded_w = out.width()
          decoded_h = out.height()
          luma = reader.mean_luma(out)
          zero_copy_reads = zero_copy_reads + 1
          out.close()
        }
        @AvCodec.ReceiveOutcome::Eagain => break
        @AvCodec.ReceiveOutcome::Eof => break
      }
    }
    fp.close()
  }
  dec.send_packet(None)
  while true {
    match dec.receive_frame_outcome() {
      @AvCodec.ReceiveOutcome::Frame(out) => {
        decoded_frames = decoded_frames + 1
        decoded_w = out.width()
        decoded_h = out.height()
        luma = reader.mean_luma(out)
        zero_copy_reads = zero_copy_reads + 1
        out.close()
      }
      @AvCodec.ReceiveOutcome::Eagain => continue
      @AvCodec.ReceiveOutcome::Eof => break
    }
  }

  params.close()
  bsf.close()
  sws.close()
  sws_slice.close()
  pipe.close()
  enc.close()
  dec.close()
  demux.close()

  {
    src_width: src_w,
    src_height: src_h,
    filter_desc,
    filtered_width: filtered_w,
    filtered_height: filtered_h,
    scaled_width: scaled_w,
    scaled_height: scaled_h,
    slice_mean_y,
    decoded_width: decoded_w,
    decoded_height: decoded_h,
    decoded_frames,
    encoded_packets: packets.length(),
    bsf_packets,
    muxed_bytes: muxed.length(),
    container,
    title,
    stream_title,
    zero_copy_reads,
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
/// Stage 3: audio path used by main and moon test.
pub fn run_audio_pipeline() -> AudioReport raise @FfmpegRuntime.FFmpegError {
  let in_rate : Int32 = 44100
  let out_rate : Int32 = 48000
  let n_in : Int32 = 4096
  let chunk : Int32 = 1024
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

  // Buffer all resampled stereo S16 into an AudioFifo, then read it back
  // in fixed 1024-sample chunks (typical encoder frame size).
  let fifo = @AvUtil.AudioFifo::new(@AvUtil.AV_SAMPLE_FMT_S16, 2, 4096)
  for frame in resampled {
    let n = frame.nb_samples()
    match frame.plane_bytes(0, n * 4) {
      Some(pcm) => fifo.write_bytes(pcm, n)
      None => abort("resampled frame has no sample data")
    }
    frame.close()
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
  let meta = @AvUtil.Dictionary::new()
  meta.set("title", "mbt-ffmpeg audio")
  mux.set_metadata_dict(meta)
  mux.write_header()

  let mut pts = 0L
  let mut fifo_chunks = 0
  while fifo.size() > 0 {
    let take = if fifo.size() < chunk { fifo.size() } else { chunk }
    let pcm = fifo.read_bytes(take)
    let frame = @SwResample.alloc_audio_frame(
      take,
      @SwResample.SAMPLE_FMT_S16,
      out_rate,
      @SwResample.CHANNEL_LAYOUT_STEREO,
    )
    frame.copy_plane_from(0, pcm)
    @AvCodec.set_frame_pts(frame, pts)
    pts = pts + take.to_int64()
    enc.send_frame(Some(frame))
    ignore(drain_encode(enc, mux))
    frame.close()
    fifo_chunks = fifo_chunks + 1
  }
  enc.send_frame(None)
  ignore(drain_encode(enc, mux))
  mux.write_trailer()
  let muxed = mux.finalize()
  mux.close()
  meta.close()
  fifo.close()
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
  let dmeta = demux.metadata()
  let title = match dmeta.get("title") {
    Some(t) => t
    None => ""
  }
  dmeta.close()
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
    fifo_chunks,
    decoded_samples,
    decoded_rate,
    muxed_bytes: muxed.length(),
    title,
    has_energy: energy,
  }
}

///|
/// PCM encode->decode without mux/resample: works on native and on JS
/// without the Wasm bridge (pcm_s16le is a pure-JS passthrough).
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
    assert_true(@SwResample.version_major() >= 4U)
    assert_true(@AvFilter.version_major() >= 8U)
    assert_true(@AvDevice.version_major() >= 58U)
  }
}

///|
test "pipeline: capability probe finds pipeline components" {
  if @FfmpegRuntime.backend_name() == "js-wasm" &&
    !@FfmpegRuntime.is_wasm_ready() {
    return
  }
  let r = run_capability_probe()
  assert_true(r.mpeg4_encoder)
  assert_true(r.mpeg4_decoder)
  assert_true(r.pcm_encoder)
  assert_true(r.hflip_filter)
  assert_true(r.null_bsf)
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
      assert_eq(r.bsf_packets, r.encoded_packets)
      assert_true(r.muxed_bytes > 0)
      assert_eq(r.zero_copy_reads, r.decoded_frames)
      assert_eq(r.title, "mbt-ffmpeg pipeline")
      // Source is half Y=60 / half Y=200, mean 130; MPEG-4 is lossy.
      assert_true(r.mean_y > 100)
      assert_true(r.mean_y < 170)
      assert_true(r.slice_mean_y > 100)
      assert_true(r.slice_mean_y < 170)
    }
  }
}

///|
test "pipeline: audio S16 44.1k mono -> SwResample 48k stereo -> AudioFifo -> WAV" {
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
      assert_true(r.fifo_chunks > 0)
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
