# Changelog

## Unreleased

- Coordinator close-out: all seven libav\* packages (`AvUtil`, `AvCodec`,
  `AvFormat`, `SwScale`, `SwResample`, `AvFilter`, `AvDevice`) plus
  `FfmpegRuntime` are **accepted** on `native+js`.
- `AvDevice` Wasm C-ABI (`mbt_wasm_avdevice_*`) wired through
  `wasm/mbt_ffmpeg_wasm.c`, `wasm/bridge.mjs`, and CI (`libavdevice-dev`).
- `AvFormat` in-memory **MP4 / Matroska (MKV)** video mux via
  `set_stream_video` / `copy_codec_parameters`.

## 0.1.0

- Bootstrap `opraying/ffmpeg` (native-only): `FfmpegRuntime` (`FFmpegError`),
  `AvUtil` slice (versions, configuration, `av_rescale_q` shim, time bases),
  `AvCodec` slice (versions, codec names, decoder lookup), `AvFormat` slice
  (`FormatContext` open/probe/close with GC finalizer), `examples/probe`.
- `scripts/prebuild.mbtx`: per-package `pkg-config` link flags from
  `generated/*/link.json` (mbt-linux pattern); no machine-local paths.
- Infrastructure for parallel per-library porting: `scripts/ffmpeg-build.sh`,
  `scripts/check-tree.sh`, `scripts/inventory-headers.sh`, `docs/PORTING.md`.
