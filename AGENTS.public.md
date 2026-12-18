# ffmpeg (`opraying/ffmpeg`) — consumer guide

Cross-platform MoonBit bindings for FFmpeg's libav* C libraries
(`supported_targets = "native+js"`):
- **Native** (macOS, iOS, Android, Linux): link flags are resolved at build
  time by `scripts/prebuild.mbtx` from host `pkg-config` or a cross-target
  LGPL prefix (`FFMPEG_TARGET` / `FFMPEG_PREFIX`).
- **Web / Wasm** (`--target js`): loads an Emscripten-compiled FFmpeg Wasm
  module via `wasm/bridge.mjs` (`initFfmpegWasm()`) and exposes the same
  MoonBit package API.

## Packages

| Package | Wraps | Public surface |
| --- | --- | --- |
| `opraying/ffmpeg/FfmpegRuntime` | shared runtime | `FFmpegError`, `ErrorKind`, `averror_eof/eagain/...`, `error_message`, `check`, `backend_name`, `is_wasm_ready` |
| `opraying/ffmpeg/AvUtil` | `libavutil` | `Frame` (safe `has_plane`/`plane_bytes`/`copy_plane_from`), `Rational`, `Dictionary`, `rescale_q`, `AV_TIME_BASE` |
| `opraying/ffmpeg/AvCodec` | `libavcodec` | `Codec`, `CodecContext`, `Packet`, `ReceiveOutcome`, `send_packet`, `receive_frame` |
| `opraying/ffmpeg/AvFormat` | `libavformat` | `FormatContext`, `open_input` / `open_output_bytes` (WAV, MPEG-TS, **MP4**, **MKV**), `set_stream_video`, `read_packet`, `find_best_stream`, `stream_*`, `duration`, `close` |
| `opraying/ffmpeg/SwScale` | `libswscale` | `SwsContext`, `get_context`, `scale`, `AV_PIX_FMT_*`, `SWS_*` |
| `opraying/ffmpeg/SwResample` | `libswresample` | `Context`, `Params`, `open`, `convert`, `flush`, `SAMPLE_FMT_*`, `CHANNEL_LAYOUT_*` |
| `opraying/ffmpeg/AvFilter` | `libavfilter` | `FilterGraph`, `buffersrc`/`buffersink`, `video_pipeline` / `audio_pipeline` |
| `opraying/ffmpeg/AvDevice` | `libavdevice` | `register_all`, `input_*_devices` / `output_*_devices`, `find_input_device` / `find_output_device` |

## Consumer Invariants & Pitfalls

- **Native host**: needs FFmpeg dev libraries (`brew install ffmpeg` on macOS,
  `libav*-dev` on Linux, or `FFMPEG_PREFIX` pointing to a `build-ffmpeg.sh`
  LGPL slice for iOS/Android/macOS static builds).
- **Web / JS**: call `initFfmpegWasm()` from `wasm/bridge.mjs` before invoking
  C-backed decode/demux APIs; otherwise they raise
  `FFmpegError` with `kind() == NotInitialized`.
- **No raw pointers in public API**: frame plane data crosses as safe MoonBit
  `Bytes` (`plane_bytes` / `copy_plane_from`).
- **Handles**: every owning handle has an idempotent `close()` plus a native
  Class-A GC finalizer on drop.
