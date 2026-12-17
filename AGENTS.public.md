# ffmpeg (`opraying/ffmpeg`) — consumer guide

MoonBit bindings for FFmpeg's libav* C libraries. **Native-only**
(`--target native`); there is no JS/Wasm build because FFmpeg is a
native C library. Link flags are resolved at build time by
`pkg-config` (see [Host requirements](#host-requirements)) — consumers
never pass `-lavcodec` etc. themselves.

## Architecture

- `FfmpegRuntime` — shared error type (`FFmpegError(code, message)`)
  and the C helpers every other package links against.
- One package per C library: `AvUtil` (libavutil), `AvCodec`
  (libavcodec), `AvFormat` (libavformat). `AvFilter`, `SwScale`,
  `SwResample`, `AvDevice` follow the same shape.
- Low-level facades are generated from headers; idiomatic overlays sit
  next to them. Handles (`FormatContext`, later `CodecContext`,
  `Frame`, `Packet`) are GC-tracked: dropping the last reference
  closes/frees them, and each handle also has an explicit,
  idempotent `close()`/`free()` for deterministic release.

## Packages

| Package | Wraps | Day-one surface |
| --- | --- | --- |
| `opraying/ffmpeg/FfmpegRuntime` | shared runtime | `FFmpegError`, `error_message`, `check` |
| `opraying/ffmpeg/AvUtil` | libavutil | `version_major/minor/micro`, `configuration`, `rescale_q`, `AV_TIME_BASE` |
| `opraying/ffmpeg/AvCodec` | libavcodec | version queries, `codec_name`, `decoder_exists` |
| `opraying/ffmpeg/AvFormat` | libavformat | `FormatContext`, `open_input`, `stream_count/codec_name/duration`, `duration`, `close` |

## Common Usage Patterns

```moonbit
import {
  "opraying/ffmpeg/AvFormat",
  "opraying/ffmpeg/FfmpegRuntime",
  "moonbitlang/core/encoding/utf8",
}

// `path` is UTF-8 bytes (libav takes C strings), no interior NUL.
let ctx = try {
  @AvFormat.open_input(@utf8.encode("tone.wav"))
} catch {
  e : @FfmpegRuntime.FFmpegError => abort("open failed: \{e}")
}
println("streams: \{ctx.stream_count()}")
match ctx.stream_codec_name(0) {
  Some(name) => println("stream 0 codec: \{name}")
  None => ()
}
ctx.close() // idempotent; the GC finalizer would also close on drop
```

Errors from every fallible binding raise
`@FfmpegRuntime.FFmpegError(code~, message~)`, where `code` is the raw
negative libav `AVERROR` value and `message` is `av_strerror(code)`.

## Consumer Invariants & Pitfalls

- **You need FFmpeg development libraries on the build host**
  (Homebrew `ffmpeg` on macOS; `libav*-dev` on Linux; a Nix shell
  exposing `.pc` files). Without them the build fails at link time
  with undefined `av_*` symbols. Point `FFMPEG_PKG_CONFIG_PATH` at
  the directory containing `libavcodec.pc` for non-standard prefixes.
- **Paths are `Bytes`, not `String`**: pass UTF-8 via
  `@utf8.encode(path)`; interior NUL bytes
  are rejected with `EINVAL`. String convenience wrappers arrive with
  the overlays.
- **Durations**: container/stream durations are in `AV_TIME_BASE`
  (microsecond) units; unknown durations are `None`, never `-1` or
  `INT64_MIN` leaking through the API.
- **Threads**: libav contexts are not internally synchronized for
  concurrent use of one handle. The MoonBit native runtime is
  single-threaded RC; do not share a `FormatContext` across OS
  threads. Decoding, where supported, releases nothing into C
  callbacks on day one.
- **Version skew**: the bindings target the FFmpeg version installed
  on the host (9.x / libavcodec 63 at time of writing). APIs are
  versioned by the host headers the generator reads; mixing headers
  from one FFmpeg with libraries from another is unsupported.
