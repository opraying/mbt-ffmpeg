# Architecture: `opraying/ffmpeg`

FFmpeg itself is a suite of C libraries. The bindings mirror that split —
one MoonBit package per C library — with a shared runtime underneath and
idiomatic overlays on top. The reference points are rust-ffmpeg
(`zmwangx/rust-ffmpeg`, the Rust bindings: generated low-level `ffmpeg-sys`
FFI under a safe high-level API, with modules mirroring the C libraries:
`util`, `format`, `codec`, `device`, `filter`, `software`) and the
existing MoonBit package `NoahLiu/ffmpeg-mbt@0.3.0` (inspected from
mooncakes; see "Prior MoonBit art" below). This repo is an independent
`opraying/*` implementation, not a fork of either.

## Layers

```
examples/            probe (ffprobe-style) + pipeline (encode/mux/demux E2E)
  ▲
<Pkg> overlays        hand-written idiomatic API (builders, RAII helpers)
  ▲
<Pkg> *.generated.*   generated facades from FfmpegTools manifests
  ▲                    (direct externs + glue shims for inline/variadic)
FfmpegRuntime          FFmpegError, av_strerror, bytes/cstring/path helpers
  ▲
libav* (system)        discovered by pkg-config, linked via prebuild
```

- **`FfmpegRuntime`** — errors and cross-package C helpers. Every package
  imports it (which also pulls its stub object into the link closure).
- **Generated facades** (`<Pkg>/*.generated.{mbt,c}`, symlinks into
  `generated/`) — mechanical transliteration of curated header manifests:
  direct `extern "C"` for exported symbols, C glue for `static inline`,
  variadic, and pointer-out-parameter shapes, struct-field accessors in C.
- **Overlays** (`<Pkg>/*.mbt` next to `moon.pkg`, tagged
  `/// - **Overlay**: <role>`) — the rust-ffmpeg-style safe layer:
  builders for codec/format contexts, iterator-shaped packet/frame loops,
  `String`-path and `Bytes`-payload conveniences.
- **Day-one slices** (`avutil.mbt`, `avcodec.mbt`, `avformat.mbt` +
  `glue.c`) are hand-written in exactly the generated shape, so the
  generator replacing them later is a mechanical swap, not a redesign.

## Ownership model (the short version)

| C type | MoonBit handle | Free (explicit / finalizer) |
| --- | --- | --- |
| `AVFormatContext*` | `FormatContext` / `FormatOutputContext` | `avformat_close_input` / trailer + `avio_closep` |
| `AVCodecContext*` | `CodecContext` | `avcodec_free_context` |
| `AVCodecParameters*` | `CodecParameters` | `avcodec_parameters_free` |
| `AVFrame*` | `Frame` | `av_frame_free` |
| `AVPacket*` | `Packet` | `av_packet_free` |
| `SwsContext*` | `SwsContext` | `sws_freeContext` |
| `SwrContext*` | `SwResample.Context` | `swr_free` |
| `AVFilterGraph*` | `AvFilter.FilterGraph` | `avfilter_graph_free` |
| `AVFilterContext*` | borrowed `FilterContext` view (graph-owned) | never freed on its own |
| `AVBufferRef*` (`AVHWDeviceContext`) | `HwDeviceContext` | `av_buffer_unref` |
| `AVBSFContext*` | `BitstreamFilter` | `av_bsf_free` |
| `AVBufferRef*`, `AVDictionary*` | `Dictionary` | refcount unref / `av_dict_free` |
| `const AVCodec*`, `const char*` | borrowed; never freed, copied out if stringified | — |

Rules (from the mbt-jni/mbt-linux 4-tier finalizer law):

1. Handles are **external-object payloads**, never `#external` types —
   `#external` on native suppresses the decref that runs the finalizer.
   Nullable C results cross as a `#external` `Nullable*` pointer and are
   adopted (`None` iff NULL) in MoonBit.
2. Finalizers are **Class A**: direct, non-blocking close/free calls on
   the finalizing thread. No GIL release, no MoonBit upcall, no I/O wait.
   Every handle also exposes an explicit idempotent `close()` for
   deterministic release; close-then-drop is safe (slot nulled in C).
3. Every `extern "C"` GC parameter is annotated `#borrow` (read-only,
   never retained by C) or `#owned` (C consumes exactly one reference on
   every path). Borrowed `Bytes` are read through
   `mbt_ffmpeg_bytes_ptr/len`; C never mutates MoonBit memory.
4. **Struct fields are read in C accessors.** libav struct layouts vary
   across FFmpeg versions and ABIs; a MoonBit-side repr(C) mirror would
   silently rot. The generator emits accessors for exactly the fields an
   overlay needs.
5. Strings: C-owned strings are copied into fresh MoonBit `Bytes` and
   decoded lossily at the overlay boundary. Paths are UTF-8 `Bytes`
   without interior NUL (`EINVAL` otherwise); `String` conversion happens
   in MoonBit (`@utf8.encode`), never UTF-16→UTF-8 in C glue.

## Error model

libav reports failures as negative `AVERROR` codes. `FFmpegError(code,
message)` (`pub(all) suberror` in `FfmpegRuntime`) carries the raw code
plus `av_strerror(code)`. `check(code)` raises iff `code < 0` — the exact
libav convention — and APIs whose success values can be negative (e.g.
`av_read_frame` at EOF returns `AVERROR_EOF`) must not use `check`; they
map codes explicitly in the overlay. EOF is a value, not an error, in the
packet-reading overlay — rust-ffmpeg's typed `Error` enum makes this
explicit with an `Eof` variant; our raw-code model keeps the same
information (`code` field) without an enum fork per package.

## Linking model

`scripts/prebuild.mbtx` (the mbt-linux/mbt-webgpu pattern) runs before
every consumer build:

- reads `generated/<Pkg>/link.json` (`pkg_config` modules per package),
- discovers the `.pc` directory (`FFMPEG_PKG_CONFIG_PATH` →
  `$PKG_CONFIG_PATH` → `brew --prefix ffmpeg` → standard prefixes →
  `pkg-config` defaults),
- emits per-package `link_configs` (`opraying/ffmpeg/<Pkg>` →
  `pkg-config --libs …`) and the `FFMPEG_STUB_CC_FLAGS` var
  (`-O2 -DNDEBUG ` + `pkg-config --cflags …`) consumed whole-string as
  `"stub-cc-flags": "${build.FFMPEG_STUB_CC_FLAGS}"`.

Consequences: `moon.pkg` files carry **no** link flags and **no**
machine paths; the same consumer build works against Homebrew, Nix, or
system FFmpeg by only changing discovery. Missing FFmpeg ⇒
`FFMPEG_FOUND=0` + loud link failure (by design).

Two deliberate deviations from the mbt-linux schema, recorded here so
future ports do not "fix" them blindly:

- **`link.json` has no `soname`.** Linux pins sonames for its zig
  cross-build ELF stubs; libav sonames vary by FFmpeg version
  (libavutil `.61` on FFmpeg 9.x, `.56` on 4.x), so a pinned soname
  would lie. Host `pkg-config` discovery is the contract; a future
  cross mode reintroduces sonames per-target.
- **Glue includes libav headers** (unlike linux's headerless stubs).
  Field accessors and `static inline` shims (`av_rescale_q`) cannot be
  written headerless — there is no symbol to link and no layout to
  trust without the header. Host-only discovery is the price.

**Generated-submodule decision (deferred to the generator milestone).**
The ten codegen repos keep `*.generated.*` in the `opraying/mbt-generated`
submodule (branch per repo). This repo has no generated content yet, so
`generated/` currently holds only `link.json`. When `FfmpegTools` lands,
the coordinator (not a package agent) creates branch `ffmpeg` in
`opraying/mbt-generated`, moves generated stubs there, adds tracked
relative symlinks `<Pkg>/*.generated.*`, and bumps the submodule pointer
per regenerate — until then the pointer would dangle at an unpushed
commit. See `PORTING.md` coordinator steps.

## Prior Rust art: rust-ffmpeg (`zmwangx/rust-ffmpeg` + `rust-ffmpeg-sys`)

Verified against the sources (FFmpeg itself is C + hand-written asm —
3,293 `.c` / 1,173 `.h` / 384 asm files at `release/8.0`; the hostname
`ffmpeg` CLI is a thin C front-end over the same seven libraries):

- **Two crates, two repos.** `ffmpeg-sys-next` (bindgen 0.73 over the
  system headers, handwritten supplements for inline/macro gaps like
  `rational`/`error`/`pixfmt`, discovery: build-from-source →
  `$FFMPEG_DIR` → vcpkg → pkg-config) under the safe `ffmpeg-next`.
  Our stack maps 1:1 in shape: generated `<Pkg>/*.generated.*` facades
  are the `-sys` layer; hand-written overlays are the safe layer. The
  sys crate's own handwritten-supplement files validate our
  glue-shim triage for inline APIs.
- **Feature → C-lib mapping = our package split.** `codec→avcodec`,
  `format→avformat+codec`, `device→avdevice+format`, `filter→avfilter`,
  `software-scaling→swscale`, `software-resampling→swresample`;
  `libavutil` is always bound (not feature-gated) — same reason
  `AvUtil` is milestone 1 and `FfmpegRuntime` links it.
- **Ownership patterns to mirror in overlays** (see `PORTING.md`):
  `Drop` = the C free function on every wrapper; typestate codec
  lifecycle (`Context → Decoder → Opened`, only `Opened` may
  send/receive/flush — impossible states unrepresentable); typed
  newtypes over one C struct (`Video(Frame)`/`Audio(Frame)` with typed
  plane accessors, `decoder::{Video,Audio,Subtitle}`) via checked
  downcasts; `wrap`(borrowed)/`empty`(owning)/`disown` triad for
  crossing FFI boundaries; custom `AVIOContext` bridging where the
  format context *owns* the foreign object (the owner-outlives-pointer
  problem) — our AvFormat milestone must solve AVIO the same way.
- **Version handling**: compile-time probe (`pkg-config --modversion`
  + header guards → `ffmpeg_<x>_<y>` cfgs), crate versions track
  FFmpeg `major.minor`. We record host versions per test run
  (`PORTING.md`) and never hardcode an FFmpeg version feature.
- **Licensing correction to earlier drafts**: FFmpeg is mostly
  LGPL-2.1+; only optional parts pull GPLv2+/GPLv3 (`--enable-gpl`,
  certain filters/asm, libx264). Homebrew's build enables GPLv3, so
  consumers linking it inherit GPLv3 terms for the combined binary.

## Prior MoonBit art: `NoahLiu/ffmpeg-mbt@0.3.0`

Verified by inspecting the published package (single module, single
`src/` package, MIT-licensed package over LGPLv3 vendor FFmpeg):

- **Decode-only.** Its vendor builds pass `--disable-encoders
  --disable-muxers --disable-avdevice --disable-avfilter` (despite the
  registry description mentioning transcoding/muxing). The API is a
  `Demuxer` (probe + `decode_rgba`/`decode_pcm` + seek, one stream of
  each kind, fixed RGBA/BGRA/s16 output), subtitle cues, and a
  `RawVideoDecoder` for bare h264/h265/AV1 packets. No packet-level API,
  no encode/mux/filter/device, no stream-index selection, stringly-typed
  3-variant errors.
- **Linking independently validates our model**: a
  `--moonbit-unstable-prebuild` hook emitting vars + `link_configs`,
  pkg-config-first on Linux/macOS, with an additional sha256-checked
  vendor-archive fallback (per-OS, `-Wl,-rpath`) that this repo
  deliberately does **not** adopt — system discovery only keeps our
  builds reproducible and license-clean (no downloaded binaries).
- **Handle pattern differs, on purpose**: it uses `#external` opaque
  types boxed immediately to dodge GC `mi_free` crashes. We use
  external-object payloads with Class-A finalizers instead (see
  Ownership) — both are legitimate; ours gives deterministic
  finalizer-driven close for `AVFormatContext`-class handles.
- Notable extras worth porting as overlay ideas (not code): honest
  hardware-decode fallback reporting (`hw_status` 0/1/2 + reason),
  subtitle cue normalization, and a 1-second-clip test corpus
  (`testdata/`: mp3/ogg/m4a/wav/mp4/avi/raw streams) — our `PORTING.md`
  fixture approach follows this precedent.
- Cautionary notes: its README example omits the required
  `open_video_decoder()` call (decode returns `None` without it), and
  vendor fallback archives exist only for Linux x86_64 / macOS arm64.

## What transfers from mbt-objc2 / mbt-linux — and what does not

Transfers: manifest-driven generation into `generated/` symlinks,
skip triage (Cannot / Not yet / glue), `port-status: smoke|accepted`
markers, per-package verifier + regression sets, prebuild link injection,
"fix shared holes in the runtime/tools, never copy-paste workarounds into
the next package".

Does not transfer: ObjC runtime semantics (retain/release, classes,
selectors, blocks), GIR (Linux) or Rust-crate (objc2) input formats.
FFmpeg's input is plain C99 headers; the manifest is curated from those
headers (`scripts/inventory-headers.sh` seeds it), and the hard problems
are different: `static inline`/macro APIs that cannot link, struct-by-value
and variadic functions, and callback-heavy APIs (AVIOContext, filter
graphs) whose MoonBit closures need the usual upcall discipline.

## Platform notes

- Multi-target module (`supported_targets = "native+js"` in `moon.mod`): native (macOS, iOS, Android, Linux, Windows) + Web/Wasm (`--target js`).
- Windows: `FFMPEG_TARGET=windows-x86_64` / `windows-arm64` links a MinGW/Zig-CC
  LGPL prefix (`-lws2_32 -lbcrypt …`). Host MSYS2 / vcpkg `.pc` files are used
  when `FFMPEG_TARGET` is unset.
- Licensing posture mirrors rust-ffmpeg: bindings Apache-2.0, FFmpeg
  LGPLv2.1+ (GPLv3 in `--enable-gpl` builds such as Homebrew's); the
  consumer owns that compliance surface.

### Build matrix (what CI and `scripts/build-ffmpeg.sh` cover)

| Target | Discovery / slice | Notes |
| --- | --- | --- |
| Linux native | host `pkg-config` (`libav*-dev`) | Ubuntu 24.04 CI: FFmpeg 6.1, **libswresample 4.x** (`swr_alloc_set_opts2` since 4.5) |
| macOS native | Homebrew `ffmpeg` `.pc` | GitHub `macos-latest` CI |
| `macos-arm64`, `ios-arm64`, `ios-sim-arm64` | `FFMPEG_TARGET` LGPL static + Apple frameworks | `scripts/build-ffmpeg.sh` |
| `android-arm64`, `android-armv7`, `android-x86_64` | `FFMPEG_TARGET` LGPL static + `-lz -lm`, 16 KB ELF | `scripts/build-ffmpeg.sh` |
| `windows-x86_64`, `windows-arm64` | `FFMPEG_TARGET` LGPL static + Win32 libs (`ws2_32`, `bcrypt`, …) | `scripts/build-ffmpeg.sh` (`zig cc` or `*-w64-mingw32-gcc`) |
| Web / Wasm | Emscripten LGPL + `wasm/mbt_ffmpeg_wasm.c` | `--target js`; live handle tables for AvUtil/AvCodec/AvFormat/SwScale/SwResample/AvFilter/AvDevice |

CI (`.github/workflows/ci.yml`) on Ubuntu 24.04 and macOS runs
`moon check --deny-warn` + `moon test` for **native and js** (all seven
libav\* packages + `FfmpegRuntime`), `examples/probe`, `examples/pipeline`,
host `cc -Werror` of `wasm/mbt_ffmpeg_wasm.c` (with `libavdevice` +
`libavfilter` cflags), `node wasm/test-bridge.mjs`, and
`./scripts/check-tree.sh`.

## End-to-end pipeline example

`examples/pipeline` (`supported_targets = "native+js"`) is the
cross-module acceptance program:

1. **Video** — synthetic YUV420P `AvUtil.Frame` → `AvFilter`
   `FilterGraph::video_pipeline(..., "hflip")` → `SwScale` 80×60→160×120
   → `AvCodec` MPEG-4 encode → `AvFormat.open_output_bytes("mpegts")` +
   `set_stream_video` → `open_input_bytes` → decode → width/height +
   mean-luma checks. AvFormat also muxes **MP4** and **Matroska (MKV)**
   in-memory (`open_output_bytes("mp4"|"matroska")` with
   `set_stream_video` / `copy_codec_parameters` / `set_stream_extradata`);
   those containers are covered by `AvFormat` package tests.
2. **Audio** — synthetic PCM S16 44.1 kHz mono → `SwResample` 48 kHz
   stereo → `pcm_s16le` encode → WAV `open_output_bytes` / `set_stream_audio`
   → demux → decode → sample-count + energy checks.
3. **JS** — without `wasm/bridge.mjs`, C-backed steps raise
   `NotInitialized`; `pcm_s16le` encode/decode still runs as a pure-JS
   passthrough so `moon test --target js` and `moon run --target js`
   stay green.

## Cross-Platform & Web/Wasm Architecture (Phase 1)

- **Multi-target `native+js`**: `moon.mod` and every package declare
  `supported_targets = "native+js"`, splitting shared API (`<pkg>.mbt`),
  native C glue (`<pkg>_native.mbt` + `glue.c`), and JS/Wasm backend
  (`<pkg>_js.mbt`) via `moon.pkg` `targets`.
- **Native cross-targets**: `scripts/prebuild.mbtx` supports `FFMPEG_TARGET`
  (`macos-arm64`, `ios-arm64`, `ios-sim-arm64`, `android-arm64`,
  `android-armv7`, `android-x86_64`, `linux`, `windows-x86_64`,
  `windows-arm64`) and `FFMPEG_PREFIX` /
  `FFMPEG_VENDOR_DIR`, linking LGPL static slices built by
  `scripts/build-ffmpeg.sh` plus Apple frameworks (`VideoToolbox`,
  `AudioToolbox`, `CoreMedia`, `CoreVideo`, `Security`, `Foundation`),
  Android system libs (`-lz -lm` + 16KB page alignment), or Windows GNU
  libs (`-lws2_32 -lbcrypt -lsecur32 -lole32 …`). When unset on
  a native host, zero-config host `pkg-config` discovery remains the default.
- **Web / Wasm (`--target js`)**: `scripts/build-ffmpeg.sh wasm` builds LGPL
  `libav*.a` with Emscripten (`emconfigure`/`emmake`) and links
  `wasm/mbt_ffmpeg_wasm.c` into `vendor/wasm/mbt_ffmpeg.mjs` +
  `vendor/wasm/mbt_ffmpeg.wasm`. `wasm/bridge.mjs` installs
  `globalThis.__mbt_ffmpeg_wasm` for `FfmpegRuntime/runtime_js.mbt`.
- **Safe plane data**: `AvUtil.Frame` exposes `has_plane`, `plane_bytes`,
  and `copy_plane_from` (`Bytes`-based); `FrameRawPtr` and `PacketRawPtr`
  are strictly `priv` inside `*_native.mbt`.
