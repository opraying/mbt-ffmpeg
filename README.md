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

## Example: unified end-to-end pipeline

```bash
moon run examples/pipeline --target native
moon run examples/pipeline --target native -- AvFormat/testdata/tone.wav   # + ffprobe-style file inspection
moon run examples/pipeline --target js                                     # pure-JS fallback without the Wasm bridge
```

`examples/pipeline` is the single example (it absorbed the former
standalone ffprobe-style example). It behaves like a mini studio / media inspector and
exercises all seven libav* libraries:

1. **Capability probe** — backend, all seven library versions, hardware
   device types (`AvUtil::list_hw_device_types`), `AvDevice` input/output
   device counts, and lookups for the codecs, `hflip` filter and bitstream
   filters the pipeline uses.
2. **Video** — 8 synthetic YUV420P 80x60 frames -> `AvFilter`
   (`buffer -> hflip -> buffersink`) -> `SwScale` 160x120 (full-frame
   `scale` plus a two-slice `scale_slice` check) -> MPEG-4 encode -> Matroska
   in-memory mux with `AvUtil::Dictionary` container/stream metadata ->
   demux and inspection (container, streams, metadata) -> `null`
   `BitstreamFilter` -> decode -> zero-copy `Frame::plane_size` +
   `Frame::read_plane_into` into one reused `FixedArray[Byte]` -> luma check.
3. **Audio** — 44.1 kHz mono PCM -> `SwResample` 48 kHz stereo ->
   `AvUtil::AudioFifo` re-chunking -> `pcm_s16le` encode -> WAV mux with
   metadata -> demux/probe -> decode -> energy check.
4. **Pure-JS fallback** — `pcm_s16le` passthrough also runs on
   `--target js` without the Wasm bridge (C-backed stages print a skip).

An optional media path argument is opened and its streams are listed
(native only).

## Choosing an FFmpeg version, size profile, or custom components

**Version.** Host native builds use the system FFmpeg found by
`pkg-config` (Homebrew, `libav*-dev`, Nix). Cross builds use
`scripts/build-ffmpeg.sh`:

```bash
./scripts/build-ffmpeg.sh ios-sim-arm64                 # default FFmpeg 7.1.1
./scripts/build-ffmpeg.sh android-arm64 --version 7.1.1  # pick a release
./scripts/build-ffmpeg.sh wasm --ffmpeg-src /path/to/ffmpeg-src
FFMPEG_PREFIX=/path/to/prefix ./scripts/build-ffmpeg.sh windows-x86_64
```

**Size profile.** `FFMPEG_PROFILE` works for every target (`wasm`,
`macos-arm64`, `ios-arm64`, `ios-sim-arm64`, `android-*`,
`windows-*`). The default `full` keeps the previous behavior.

| Profile | Contents | Wasm `.wasm` raw / gzip | Wasm linear memory after init | macOS arm64 static libs |
| --- | --- | --- | --- | --- |
| `full` (default) | all components | 16.79 MB / 6.41 MB | 41.13 MB | 29.7 MB |
| `full-small` | all components, `-Oz --enable-small` | 11.67 MB / 5.29 MB | 40.81 MB | — |
| `web-core` | common web video/audio codecs, MP4/WebM/MKV/TS/WAV, common filters | 3.51 MB / 1.47 MB | 34.13 MB | 7.5 MB |
| `audio-only` | audio codecs, containers, filters | 1.95 MB / 898 KB | 33.19 MB | — |
| `minimal` | MPEG-4 + `pcm_s16le`, MPEG-TS/WAV, `hflip` | 1.41 MB / 611 KB | 17.19 MB | 3.2 MB |

```bash
FFMPEG_PROFILE=web-core ./scripts/build-ffmpeg.sh wasm
FFMPEG_PROFILE=minimal  ./scripts/build-ffmpeg.sh ios-sim-arm64
FFMPEG_PROFILE=web-core ./scripts/build-ffmpeg.sh android-arm64
```

Trimmed profiles use `--disable-everything` plus a component list and
`--disable-devices` while keeping `--enable-avdevice`, so all C-ABI
exports and `AvDevice` bindings stay link-compatible. Builds that include
FFT-based audio codecs (AAC/MP3/Opus/...) keep ~16 MB of FFT tables in
runtime memory; `minimal` avoids them.

**Custom extensions.** `FFMPEG_CONFIGURE_EXTRA` is appended last for any
target and profile, so you can add (or re-enable) codecs, filters, or
external libraries:

```bash
FFMPEG_PROFILE=minimal \
FFMPEG_CONFIGURE_EXTRA="--enable-decoder=vp8 --enable-filter=negate --enable-bsf=null" \
  ./scripts/build-ffmpeg.sh wasm
```

FFmpeg components are compiled into static registration tables, so an
app cannot add a codec by importing a MoonBit package; choose or extend
the build instead. Ship one or more profile/custom builds and, on the
web, load the variant you need:

```js
import { initFfmpegWasm, resetFfmpegWasm } from "./wasm/bridge.mjs";
import createWebCore from "./vendor/web-core/mbt_ffmpeg.mjs";

await initFfmpegWasm(createWebCore, { locateFile: (f) => "/assets/web-core/" + f });
// Switch to another build: drop the old bridge (stale handles are invalidated),
// then initialize the other module factory.
resetFfmpegWasm();
await initFfmpegWasm(createCustomBuild);
```

**Probe capabilities at runtime** so the app adapts to whatever the loaded
build contains:

```moonbit
let has_h264 = @AvCodec.decoder_exists(@utf8.encode("h264"))
let has_hflip = @AvFilter.Filter::find_by_name("hflip") is Some(_)
let has_bsf = @AvCodec.BitstreamFilter::exists("h264_mp4toannexb")
let hw = @AvUtil.list_hw_device_types()
let inputs = @AvDevice.input_video_devices()
```

`examples/pipeline` prints exactly this probe as its first stage.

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
packages, `examples/pipeline`, host `cc -Werror` of
`wasm/mbt_ffmpeg_wasm.c` (including `libavdevice` and `libavfilter`), and
`node wasm/test-bridge.mjs`.

## Web Worker, Wasm SIMD & Multi-Threading

- **Off-main-thread Web Worker** (`wasm/worker.mjs` + `wasm/worker-client.mjs`):
  ```js
  import { createFfmpegWorkerClient } from "./wasm/worker-client.mjs";
  const client = createFfmpegWorkerClient(new URL("./wasm/worker.mjs", import.meta.url));
  await client.init({ moduleUrl: "./vendor/wasm/mbt_ffmpeg.mjs" });
  const info = await client.probe(mediaArrayBuffer); // zero-copy Transferable
  client.terminate();
  ```
- **Optional Wasm SIMD & Pthreads** (`scripts/build-ffmpeg.sh`):
  - `FFMPEG_WASM_SIMD=1 ./scripts/build-ffmpeg.sh wasm` adds `-msimd128` for 128-bit WebAssembly SIMD in FFmpeg C loops.
  - `FFMPEG_WASM_THREADS=1 ./scripts/build-ffmpeg.sh wasm` enables `--enable-pthreads` and `-sPTHREAD_POOL_SIZE=${FFMPEG_WASM_PTHREAD_POOL:-4}` (browsers require COOP/COEP headers for `SharedArrayBuffer`).
- **MoonBit-side SIMD post-processing (`mizchi/simd`)**: Core `opraying/ffmpeg` keeps zero external runtime dependencies. For high-throughput MoonBit-side pixel/audio kernels (`rgb_to_rgba`, grayscale, alpha blend, PCM batch ops), users can pair [`mizchi/simd`](https://github.com/mizchi/simd) (`@simdimage` / `@simd_buffer`) directly on `Bytes` / `FixedArray[Byte]` returned by `Frame::read_plane_into`.
- **Hybrid Declarative FFI & Constants Codegen** (`ffi-spec.json` + `scripts/gen-ffi.py`): Mechanical FFmpeg constants, repetitive 1:1 struct accessors, and the `wasm/exports.generated.mjs` export manifest are generated from a single declarative spec while complex ownership/finalizer/zero-copy/AVIO callback code stays hand-written. Run `python3 scripts/gen-ffi.py` after editing `ffi-spec.json` or `wasm/mbt_ffmpeg_wasm.c`; CI enforces `python3 scripts/gen-ffi.py --check --verify-headers` (compiling and running a C probe against installed FFmpeg headers to catch enum drift).
- **ABI & Public API Surface Verification**: Run `python3 scripts/check-abi.py` (enforced in CI) to verify every Native C FFI signature, every Wasm C-ABI export & JS call-site arity, strict FFmpeg header prototypes (`-Werror`), and deterministic snapshot parity against `abi-manifest.json` (`--update` after intentional API changes).
- **Prebuilt Artifacts**: Tagging `v*` (or manual `workflow_dispatch`) runs `.github/workflows/release.yml` to publish Wasm (`web-core`, `minimal`, `full`) and macOS arm64 static archives with `SHA256SUMS.txt` and `abi-manifest.json` to GitHub Releases.

## Licensing

Bindings are Apache-2.0. FFmpeg itself is LGPL-2.1-or-later when built via
`scripts/build-ffmpeg.sh` (strictly `--disable-gpl --disable-nonfree`).
Linking a GPL-enabled host build (such as Homebrew's default `ffmpeg`) is
subject to FFmpeg's own GPLv3 terms.
