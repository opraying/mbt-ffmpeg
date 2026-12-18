# opraying/ffmpeg

Cross-platform MoonBit bindings for [FFmpeg](https://ffmpeg.org)'s libav\* C
libraries (`libavutil`, `libavcodec`, `libavformat`, `libavfilter`,
`libavdevice`, `libswscale`, `libswresample`) — supporting **native** (macOS,
iOS, Android, Linux, Windows) and **Web/Wasm** via the MoonBit `js` target
(`supported_targets = "native+js"`).

- **Native (macOS / Linux host)**: zero-config `pkg-config` discovery via
  `scripts/prebuild.mbtx` (Homebrew `ffmpeg`, `libav*-dev`, or Nix).
- **Native cross-targets (macOS arm64, iOS, iOS Simulator, Android arm64/armv7/x86_64, Windows x86_64/arm64)**:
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

End-to-end encode/mux/demux (native):

```bash
moon run examples/pipeline --target native
moon run examples/probe --target native -- AvFormat/testdata/tone.wav
```

`examples/pipeline` walks every accepted package together: synthetic
YUV420P → `AvFilter` `hflip` → `SwScale` resize → MPEG-4 encode → MPEG-TS
in-memory mux/demux → decode (luma/dimension checks), plus PCM S16
44.1 kHz mono → `SwResample` 48 kHz stereo → `pcm_s16le` WAV mux/demux.
On `--target js` without the Wasm bridge, C-backed steps raise
`FFmpegError::not_initialized`; the PCM passthrough still runs.

## Packages

| Package | Wraps | Targets | Status |
| --- | --- | --- | --- |
| `opraying/ffmpeg/FfmpegRuntime` | shared runtime (`FFmpegError`, `ErrorKind`, C helpers, JS/Wasm bridge) | `native+js` | accepted |
| `opraying/ffmpeg/AvUtil` | `libavutil` (`Frame` with safe `Bytes` planes, `Rational`, `Dictionary`, `HwDeviceContext`, rescale) | `native+js` | accepted |
| `opraying/ffmpeg/AvCodec` | `libavcodec` (`Codec`, `CodecContext`, `Packet`, `CodecParameters`, `BitstreamFilter`, decode **and** encode) | `native+js` | accepted |
| `opraying/ffmpeg/AvFormat` | `libavformat` (`InputContext`/`OutputContext`, `open_path` / `open_input_bytes` / `open_output_bytes`, **MP4 / Matroska (MKV)** `set_stream_video` / `copy_codec_parameters`, `set_timeout_ms`, `read_packet`) | `native+js` | accepted |
| `opraying/ffmpeg/SwScale` | `libswscale` (`SwsContext`, whole-frame / slice / packed scaling and pixel conversion) | `native+js` | accepted |
| `opraying/ffmpeg/SwResample` | `libswresample` (`Context`, `swr_alloc_set_opts2` convert/flush, 4.5+ / FFmpeg 6.1 on Ubuntu 24.04) | `native+js` | accepted |
| `opraying/ffmpeg/AvFilter` | `libavfilter` (`FilterGraph`, `buffersrc`/`buffersink`, `video_pipeline` / `audio_pipeline`) | `native+js` | accepted |
| `opraying/ffmpeg/AvDevice` | `libavdevice` (version/config/license, `register_all`, input/output audio/video format enumeration) | `native+js` | accepted |

`accepted` means native **and** JS public signatures match, both
`--deny-warn` checks are clean, and the package tests pass on each target.
JS C-backed ops still raise `NotInitialized` until `wasm/bridge.mjs` is
loaded. All seven libav\* packages plus `FfmpegRuntime` have live
handle-table C-ABI exports in `wasm/mbt_ffmpeg_wasm.c`.

## Cross-platform build matrix

| Host / target | How FFmpeg is found | Typical CI / check |
| --- | --- | --- |
| Linux native (Ubuntu 24.04 = FFmpeg 6.1, libswresample 4.x) | `pkg-config` via `libav*-dev` | `moon check --deny-warn --target native` + `moon test --target native` |
| macOS native (Homebrew FFmpeg) | `pkg-config` / `brew --prefix ffmpeg` | same as Linux; GitHub `macos-latest` |
| iOS / iOS Simulator / Android | `FFMPEG_TARGET` + `./scripts/build-ffmpeg.sh <target>` LGPL static slice | `mx` packaging (`opraying/xtool`) |
| Windows x86_64 / ARM64 | `FFMPEG_TARGET=windows-x86_64` / `windows-arm64` + `zig cc` or MinGW | `./scripts/build-ffmpeg.sh windows-x86_64` |
| Web / Wasm (`--target js`) | Emscripten LGPL module + `wasm/bridge.mjs` | `moon check --deny-warn --target js` + `moon test --target js` |

CI (`.github/workflows/ci.yml`) runs Ubuntu 24.04 **and** macOS: tree
invariants, native + JS 0-warning check/test for all seven libav\*
packages, `examples/probe`, `examples/pipeline`, host `cc -Werror` of
`wasm/mbt_ffmpeg_wasm.c` (including `libavdevice` and `libavfilter`), and
`node wasm/test-bridge.mjs`.

## Licensing

Bindings are Apache-2.0. FFmpeg itself is LGPL-2.1-or-later when built via
`scripts/build-ffmpeg.sh` (strictly `--disable-gpl --disable-nonfree`).
Linking a GPL-enabled host build (such as Homebrew's default `ffmpeg`) is
subject to FFmpeg's own GPLv3 terms.
