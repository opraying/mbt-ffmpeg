# opraying/ffmpeg

Cross-platform MoonBit bindings for [FFmpeg](https://ffmpeg.org)'s libav\* C
libraries (`libavutil`, `libavcodec`, `libavformat`, `libavfilter`,
`libswscale`, `libswresample`) — supporting **native** (macOS, iOS, Android,
Linux) and **Web/Wasm** via the MoonBit `js` target (`supported_targets = "native+js"`).

- **Native (macOS / Linux host)**: zero-config `pkg-config` discovery via
  `scripts/prebuild.mbtx` (Homebrew `ffmpeg`, `libav*-dev`, or Nix).
- **Native cross-targets (macOS arm64, iOS, iOS Simulator, Android arm64/armv7/x86_64)**:
  set `FFMPEG_TARGET=<target>` (or `FFMPEG_PREFIX`) pointing at an LGPL static
  slice built by `./scripts/build-ffmpeg.sh <target>`.
- **Web / Wasm (`--target js`)**: pure-MoonBit types (`FFmpegError`, `ErrorKind`,
  `Rational`, `Dictionary`, in-memory `Frame`/`Packet`) work directly on JS;
  libav C operations delegate to an Emscripten-compiled LGPL FFmpeg Wasm module
  loaded via `wasm/bridge.mjs` (`globalThis.__mbt_ffmpeg_wasm`).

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

| Package | Wraps | Targets | Status |
| --- | --- | --- | --- |
| `opraying/ffmpeg/FfmpegRuntime` | shared runtime (`FFmpegError`, `ErrorKind`, C helpers, JS/Wasm bridge) | `native+js` | accepted |
| `opraying/ffmpeg/AvUtil` | `libavutil` (`Frame` with safe `Bytes` planes, `Rational`, `Dictionary`, rescale) | `native+js` | accepted |
| `opraying/ffmpeg/AvCodec` | `libavcodec` (`Codec`, `CodecContext`, `Packet`, decode loop) | `native+js` | smoke |
| `opraying/ffmpeg/AvFormat` | `libavformat` (`FormatContext`, `open_input`, stream probing, `read_packet`) | `native+js` | smoke |
| `opraying/ffmpeg/SwScale` | `libswscale` (`SwsContext`, whole-frame scaling/pixel conversion) | `native+js` | smoke |
| `opraying/ffmpeg/SwResample` | `libswresample` (`Context`, `swr_alloc_set_opts2` convert/flush) | `native+js` | smoke |
| `opraying/ffmpeg/AvFilter` | `libavfilter` (planned Phase 2) | `native+js` | not started |
| `opraying/ffmpeg/AvDevice` | `libavdevice` (optional Phase 2) | `native+js` | not started |

## Licensing

Bindings are Apache-2.0. FFmpeg itself is LGPL-2.1-or-later when built via
`scripts/build-ffmpeg.sh` (strictly `--disable-gpl --disable-nonfree`).
Linking a GPL-enabled host build (such as Homebrew's default `ffmpeg`) is
subject to FFmpeg's own GPLv3 terms.
