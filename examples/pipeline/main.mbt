///|
/// Cross-module pipeline smoke:
///
///   moon run examples/pipeline --target native
///   moon run examples/pipeline --target js
///
/// Native runs the full video (AvFilter hflip → SwScale → MPEG-4 →
/// mux/demux) and audio (SwResample → pcm_s16le WAV) paths. JS without
/// `wasm/bridge.mjs` prints the NotInitialized skip and still runs the
/// pure-JS PCM passthrough.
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
    "libavfilter=\{@AvFilter.version_major()}.\{@AvFilter.version_minor()}.\{@AvFilter.version_micro()}",
  )

  try {
    let v = run_video_pipeline()
    println(
      "video src=\{v.src_width}x\{v.src_height} filter=\{v.filter_desc} " +
      "filtered=\{v.filtered_width}x\{v.filtered_height} " +
      "scaled=\{v.scaled_width}x\{v.scaled_height} " +
      "decoded=\{v.decoded_width}x\{v.decoded_height} frames=\{v.decoded_frames} " +
      "packets=\{v.encoded_packets} muxed=\{v.muxed_bytes}B mean_y=\{v.mean_y}",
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
      "decoded_rate=\{a.decoded_rate} samples=\{a.decoded_samples} " +
      "muxed=\{a.muxed_bytes}B energy=\{a.has_energy}",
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
  println("pipeline ok")
}
