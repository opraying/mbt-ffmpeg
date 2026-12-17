///|
/// ffprobe-style smoke example: print linked libav* versions, open the
/// media file named by the first CLI arg (or a default generated fixture
/// path), and list its streams. Exits non-zero via abort on open failure.
///
///   ffmpeg -f lavfi -i sine=frequency=880:duration=1 -c:a pcm_s16le tone.wav
///   moon run examples/probe --target native -- tone.wav
fn main {
  println(
    "libavutil=\{@AvUtil.version_major()}.\{@AvUtil.version_minor()}.\{@AvUtil.version_micro()} " +
    "libavcodec=\{@AvCodec.version_major()}.\{@AvCodec.version_minor()}.\{@AvCodec.version_micro()}",
  )
  println("configuration=\{@AvUtil.configuration_string()}")
  let args = @env.args()
  let path = if args.length() > 1 { args[1] } else { "tone.wav" }
  let ctx = @AvFormat.open_input(@utf8.encode(path)) catch {
    e => abort("open_input failed: \{e}")
  }
  let n = ctx.stream_count()
  println("streams=\{n}")
  for i in 0..<n {
    let name = match ctx.stream_codec_name(i) {
      Some(s) => s
      None => "?"
    }
    let dur = match ctx.stream_duration(i) {
      Some(d) => "\{d}"
      None => "unknown"
    }
    println("stream[\{i}] codec=\{name} duration_us=\{dur}")
  }
  match ctx.duration() {
    Some(d) => println("duration_us=\{d}")
    None => println("duration_us=unknown")
  }
  ctx.close()
  // Idempotent: a second close and post-close probes must be harmless.
  ctx.close()
  assert_eq(ctx.stream_count(), 0)
  println("probe ok")
}
