// MoonBit bindings for FFmpeg's libav* C libraries (`opraying/ffmpeg`):
// libavutil, libavcodec, libavformat, libavfilter, libavdevice,
// libswscale, libswresample.
// Cross-platform (`native+js`):
//   - native: macOS, iOS, Android, Linux via host pkg-config or FFMPEG_TARGET
//     precompiled LGPL slices (see scripts/prebuild.mbtx and scripts/build-ffmpeg.sh).
//   - js: MoonBit JS target talking to Emscripten-compiled FFmpeg Wasm via the
//     FfmpegRuntime JS/Wasm bridge (see wasm/ and docs/ARCHITECTURE.md).
//
// Shipping: BUILD.md ("Shipping"). Packaging filter: .moonignore.

name = "opraying/ffmpeg"

version = "0.1.0"

repository = "https://github.com/opraying/mbt-ffmpeg"

readme = "README.md"

license = "Apache-2.0"

keywords = [
  "ffmpeg",
  "libav",
  "avcodec",
  "avformat",
  "avutil",
  "avfilter",
  "avdevice",
  "swscale",
  "swresample",
  "multimedia",
  "video",
  "audio",
  "wasm",
  "moonbit",
]

preferred_target = "native"

supported_targets = "native+js"

description = "Cross-platform MoonBit bindings for FFmpeg libav* libraries (macOS, iOS, Android, Linux native + Web/Wasm via JS target)"

// Per-package link flags from generated/*/link.json (native host pkg-config
// or FFMPEG_TARGET cross slices; no-op on js). See scripts/prebuild.mbtx.

options(
  "--moonbit-unstable-prebuild": "scripts/prebuild.mbtx",
)
