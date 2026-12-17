# Changelog

## 0.1.0

- Bootstrap `opraying/ffmpeg` (native-only): `FfmpegRuntime` (`FFmpegError`),
  `AvUtil` slice (versions, configuration, `av_rescale_q` shim, time bases),
  `AvCodec` slice (versions, codec names, decoder lookup), `AvFormat` slice
  (`FormatContext` open/probe/close with GC finalizer), `examples/probe`.
- `scripts/prebuild.mbtx`: per-package `pkg-config` link flags from
  `generated/*/link.json` (mbt-linux pattern); no machine-local paths.
- Infrastructure for parallel per-library porting: `scripts/ffmpeg-build.sh`,
  `scripts/check-tree.sh`, `scripts/inventory-headers.sh`, `docs/PORTING.md`.
