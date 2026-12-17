// MoonBit bindings for FFmpeg's libav* C libraries (`opraying/ffmpeg`):
// libavutil, libavcodec, libavformat, libavfilter, libswscale, libswresample.
// Native-only: FFmpeg has no JS/Wasm target. Header-driven manifest
// generators emit the low-level facades; hand-written overlays provide the
// idiomatic API (modelled on rust-ffmpeg's safe layer, see docs/ARCHITECTURE.md).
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
  "swscale",
  "swresample",
  "multimedia",
  "video",
  "audio",
  "moonbit",
]

preferred_target = "native"

supported_targets = "native"

description = "MoonBit bindings for FFmpeg libav* libraries (avutil/avcodec/avformat/avfilter/swscale/swresample), native-only, pkg-config linked"

// Per-package pkg-config link flags from generated/*/link.json.
// See scripts/prebuild.mbtx.

options(
  "--moonbit-unstable-prebuild": "scripts/prebuild.mbtx",
)
