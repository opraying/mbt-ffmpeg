///|
/// Unified end-to-end example (mini studio / transcoder + media inspector):
///
///   moon run examples/pipeline --target native
///   moon run examples/pipeline --target native -- AvFormat/testdata/tone.wav
///   moon run examples/pipeline --target js
///
/// Native (and JS with wasm/bridge.mjs loaded) runs: capability probe,
/// video (AvFilter hflip -> SwScale full + slice -> MPEG-4 -> Matroska mux with
/// metadata -> demux -> null BSF -> decode -> zero-copy plane reads) and
/// audio (SwResample -> AudioFifo -> pcm_s16le WAV). JS without the Wasm
/// bridge prints the NotInitialized skip and still runs the pure-JS PCM
/// passthrough. An optional media path argument is inspected ffprobe-style.
fn main {
  println(
    "backend=\{@FfmpegRuntime.backend_name()} wasm_ready=\{@FfmpegRuntime.is_wasm_ready()}",
  )
  println(
    "libavutil=\{@AvUtil.version_major()}.\{@AvUtil.version_minor()}.\{@AvUtil.version_micro()} " +
    "libavcodec=\{@AvCodec.version_major()}.\{@AvCodec.version_minor()}.\{@AvCodec.version_micro()} " +
    "libavformat=\{@AvFormat.version_major()}.\{@AvFormat.version_minor()}.\{@AvFormat.version_micro()} " +
    "libswscale=\{@SwScale.version_major()}.\{@SwScale.version_minor()}.\{@SwScale.version_micro()} " +
    "libswresample=\{@SwResample.version_major()}.\{@SwResample.version_minor()}.\{@SwResample.version_micro()} " +
    "libavfilter=\{@AvFilter.version_major()}.\{@AvFilter.version_minor()}.\{@AvFilter.version_micro()} " +
    "libavdevice=\{@AvDevice.version_major()}.\{@AvDevice.version_minor()}.\{@AvDevice.version_micro()}",
  )

  if @FfmpegRuntime.backend_name() == "native" || @FfmpegRuntime.is_wasm_ready() {
    let p = run_capability_probe()
    let hw = if p.hw_types.length() == 0 {
      "none"
    } else {
      p.hw_types.join(",")
    }
    println(
      "probe hw_types=\{hw} devices_in_video=\{p.input_video_devices} " +
      "devices_in_audio=\{p.input_audio_devices} devices_out_video=\{p.output_video_devices} " +
      "devices_out_audio=\{p.output_audio_devices} mpeg4_enc=\{p.mpeg4_encoder} " +
      "mpeg4_dec=\{p.mpeg4_decoder} pcm_s16le_enc=\{p.pcm_encoder} hflip=\{p.hflip_filter} " +
      "bsf_null=\{p.null_bsf} bsf_h264_mp4toannexb=\{p.h264_bsf}",
    )
  } else {
    println("probe: skipped (Wasm bridge not initialized)")
  }

  try {
    let v = run_video_pipeline()
    println(
      "video src=\{v.src_width}x\{v.src_height} filter=\{v.filter_desc} " +
      "filtered=\{v.filtered_width}x\{v.filtered_height} " +
      "scaled=\{v.scaled_width}x\{v.scaled_height} slice_mean_y=\{v.slice_mean_y} " +
      "container=\{v.container} title=\{v.title} stream_title=\{v.stream_title} " +
      "decoded=\{v.decoded_width}x\{v.decoded_height} frames=\{v.decoded_frames} " +
      "packets=\{v.encoded_packets} bsf_packets=\{v.bsf_packets} muxed=\{v.muxed_bytes}B " +
      "zero_copy_reads=\{v.zero_copy_reads} mean_y=\{v.mean_y}",
    )
  } catch {
    e =>
      if skip_c_backend(e) {
        println("video: skipped (\{e})")
      } else {
        abort("video pipeline failed: \{e}")
      }
  }

  try {
    let a = run_audio_pipeline()
    println(
      "audio \{a.in_rate}Hz/\{a.in_channels}ch -> \{a.out_rate}Hz/\{a.out_channels}ch " +
      "fifo_chunks=\{a.fifo_chunks} decoded_rate=\{a.decoded_rate} samples=\{a.decoded_samples} " +
      "muxed=\{a.muxed_bytes}B title=\{a.title} energy=\{a.has_energy}",
    )
  } catch {
    e =>
      if skip_c_backend(e) {
        println("audio: skipped (\{e})")
      } else {
        abort("audio pipeline failed: \{e}")
      }
  }

  let pcm = run_pcm_passthrough() catch {
    e => abort("pcm passthrough failed: \{e}")
  }
  println("pcm_passthrough samples=\{pcm.samples} rate=\{pcm.sample_rate}")

  // @env.args is unavailable on the JS target; file probing is native-only.
  let args = if @FfmpegRuntime.backend_name() == "native" {
    @env.args()
  } else {
    []
  }
  if args.length() > 1 {
    let path = args[1]
    let f = probe_media_file(path) catch {
      e => abort("open_input failed: \{e}")
    }
    println("file=\{path} format=\{f.format} streams=\{f.streams}")
    for line in f.lines {
      println(line)
    }
    println("probe ok")
  }
  println("pipeline ok")
}
