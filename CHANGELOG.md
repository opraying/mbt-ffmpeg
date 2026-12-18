# Changelog

## Unreleased

- Coordinator close-out: all seven libav\* packages (`AvUtil`, `AvCodec`,
  `AvFormat`, `SwScale`, `SwResample`, `AvFilter`, `AvDevice`) plus
  `FfmpegRuntime` are **accepted** on `native+js`.
- `AvDevice` Wasm C-ABI (`mbt_wasm_avdevice_*`) wired through
  `wasm/mbt_ffmpeg_wasm.c`, `wasm/bridge.mjs`, and CI (`libavdevice-dev`).
- `AvFormat` in-memory **MP4 / Matroska (MKV)** video mux via
  `set_stream_video` / `copy_codec_parameters`, now zero-drift on JS/Wasm
  (`mbt_wasm_set_stream_video`, `mbt_wasm_copy_codec_parameters`,
  `stream_width` / `stream_height`).
- Production file/URL I/O: `InputContext::open_path` /
  `OutputContext::open_path` plus `InputContext::set_timeout_ms`
  (`AVIOInterruptCB`). JS without Wasm raises `Unsupported`; with the
  bridge, paths go through Wasm MEMFS.
- `AvCodec::BitstreamFilter` (`av_bsf_*`) on `native+js`, including `null`
  pass-through and `h264_mp4toannexb` discovery.
- `AvUtil::HwDeviceContext` (`av_hwdevice_*`) with
  `list_hw_device_types()` and graceful missing-device errors in headless
  CI (`videotoolbox` / `mediacodec` / `vaapi` / `d3d11va` / `cuda` /
  `vulkan`).
- Windows cross-build: `windows-x86_64` and `windows-arm64` in
  `scripts/prebuild.mbtx` and `scripts/build-ffmpeg.sh` (`zig cc` or
  MinGW).
- `scripts/check-asan.sh`: AddressSanitizer / LeakSanitizer (Valgrind
  fallback) over the Wasm C-ABI harness and `examples/pipeline`.

## 0.1.0

- Bootstrap `opraying/ffmpeg` (native-only): `FfmpegRuntime` (`FFmpegError`),
  `AvUtil` slice (versions, configuration, `av_rescale_q` shim, time bases),
  `AvCodec` slice (versions, codec names, decoder lookup), `AvFormat` slice
  (`FormatContext` open/probe/close with GC finalizer), `examples/pipeline`.
- `scripts/prebuild.mbtx`: per-package `pkg-config` link flags from
  `generated/*/link.json` (mbt-linux pattern); no machine-local paths.
- Infrastructure for parallel per-library porting: `scripts/ffmpeg-build.sh`,
  `scripts/check-tree.sh`, `scripts/inventory-headers.sh`, `docs/PORTING.md`.
