# opraying/ffmpeg

MoonBit bindings for [FFmpeg](https://ffmpeg.org)'s libav\* C libraries
(libavutil, libavcodec, libavformat, libavfilter, libswscale,
libswresample) — the native multimedia stack behind decoding, encoding,
filtering, and muxing audio/video.

**Native-only** (`--target native`). Link flags are resolved by
`pkg-config` at build time; consumers need FFmpeg development libraries
on the host (Homebrew `ffmpeg` on macOS, `libav*-dev` on Linux, or a Nix
shell) or set `FFMPEG_PKG_CONFIG_PATH` to the directory containing
`libavcodec.pc`.

## Quick start

```moonbit
import {
  "opraying/ffmpeg/AvFormat",
  "opraying/ffmpeg/AvUtil",
  "moonbitlang/core/encoding/utf8",
}

println("libavutil \{@AvUtil.version_major()}.\{@AvUtil.version_minor()}")

let ctx = @AvFormat.open_input(@utf8.encode("tone.wav")) catch {
  e => abort("open failed: \{e}")
}
println("streams: \{ctx.stream_count()}")
ctx.close()
```

## Packages

- `opraying/ffmpeg/FfmpegRuntime` — `FFmpegError`, `av_strerror` helpers
- `opraying/ffmpeg/AvUtil` — libavutil: versions, configuration, rational rescaling, time bases
- `opraying/ffmpeg/AvCodec` — libavcodec: versions, codec names, decoder lookup
- `opraying/ffmpeg/AvFormat` — libavformat: opening/probing media files and streams

`AvFilter`, `SwScale`, `SwResample`, and `AvDevice` packages follow the
same per-library layout.

## Licensing

Bindings are Apache-2.0. FFmpeg is LGPL-2.1-or-later (the Homebrew build
enables GPLv3 components); linking FFmpeg into your application is
subject to FFmpeg's own licensing terms.
