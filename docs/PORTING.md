# Porting protocol: parallel per-library milestones (Phase 2)

This repo is built by sub-agents in parallel, **one package per agent**,
now that Phase 1 infrastructure (`native+js`, `FFMPEG_TARGET`, `wasm/` bridge,
`FfmpegRuntime`, `AvUtil`, CI) is in place. A porting agent ports
**exactly one** `Av*`/`Sw*` package, then stops.

## Package order and dependencies

| # | Package | C library | Depends on | State | Parallelizable now? |
| --- | --- | --- | --- | --- | --- |
| 0 | `FfmpegRuntime` | shared + JS/Wasm bridge | libavutil | **accepted** (`native+js`) | Coordinator-owned |
| 1 | `AvUtil` | `libavutil` | FfmpegRuntime | **accepted** (`native+js`) | Foundation complete |
| 2 | `AvCodec` | `libavcodec` | AvUtil, FfmpegRuntime | **accepted** (`native+js`) | Encode + `CodecParameters` + JS PCM overlay landed |
| 3 | `AvFormat` | `libavformat` | AvCodec, AvUtil | **accepted** (`native+js`) | Mux + `open_input_bytes` / `open_output_bytes`; **MP4 / Matroska (MKV)** video mux via `set_stream_video` / `copy_codec_parameters` |
| 4 | `SwScale` | `libswscale` | AvUtil | **accepted** (`native+js`) | Pixel-accurate scale + opaque-`SwsContext` geometry landed |
| 5 | `SwResample` | `libswresample` | AvUtil | **accepted** (`native+js`) | `swr_alloc_set_opts2`; version floor is **major ≥ 4** (Ubuntu 24.04 / FFmpeg 6.1 ships libswresample 4.x; API exists since 4.5) |
| 6 | `AvFilter` | `libavfilter` | AvFormat, AvCodec, AvUtil | **accepted** (`native+js`) | Graph + buffersrc/sink + `video_pipeline` / `audio_pipeline` landed |
| 7 | `AvDevice` | `libavdevice` | AvFormat, AvCodec | **accepted** (`native+js`) | version/config/license + input/output audio/video format enumeration; Wasm C-ABI `mbt_wasm_avdevice_*` |

## Per-package checklist (both native and JS/Wasm backends)

1. **Shared API (`<pkg>.mbt`)**: constants, value types, and backend-agnostic helpers. Zero raw pointers in public signatures.
2. **Native backend (`<pkg>_native.mbt` + `glue.c`)**:
   - Owning handles as `moonbit_make_external_object` with Class-A finalizers + idempotent `close()`.
   - Every `extern "C"` GC parameter annotated `#borrow`/`#owned`.
   - Any cross-package raw pointer types are `#external priv type`, never `pub`.
3. **JS/Wasm backend (`<pkg>_js.mbt`)**:
   - Exact same public signatures as native so `.mbti` matches across targets.
   - Delegate C operations to `@FfmpegRuntime.wasm_call*` / `wasm_alloc_bytes` / `wasm_read_bytes` (and report any new C exports needed in `wasm/mbt_ffmpeg_wasm.c` to the coordinator).
   - Raise `@FfmpegRuntime.FFmpegError::not_initialized(...)` cleanly when `!@FfmpegRuntime.is_wasm_ready()`.
4. **Tests**:
   - Native tests (`<pkg>_test.mbt`): real libav decode/encode/mux/scale/resample round-trips + error paths.
   - JS tests (`<pkg>_js_test.mbt`): pure-JS behavior + uninitialized `NotInitialized` error path + mock-bridge tests.
   - Set `// port-status: accepted` only when both native and JS tests pass.
5. **Self-check before exit**:

```bash
./scripts/ffmpeg-build.sh check <Pkg>
./scripts/ffmpeg-build.sh test <Pkg>
./scripts/ffmpeg-build.sh check-js
./scripts/ffmpeg-build.sh test-js <Pkg>
./scripts/check-tree.sh
moon fmt && moon info --target native
```

## Parallel-agent ground rules

- One agent = one package directory (+ its `generated/<Pkg>/link.json`).
- Coordinator owns `FfmpegRuntime/`, `wasm/`, `scripts/`, `moon.mod`, `.github/`, `examples/`, and `docs/`.
- Use the shared core workspace (`source "$HOME/.cache/mbt/workspaces/core/env.sh"`) or an ephemeral `scratchpad/<task>-ws-<MMDD>` workspace (deleted at task end).

## Coordinator close-out (Phase 2 complete)

With packages 0–7 **accepted**, the coordinator (not a package agent) owns:

- `examples/pipeline` — native+js end-to-end video + audio path using every
  accepted module together (`AvFilter` `hflip` → `SwScale` → MPEG-4 mux
  plus `SwResample` WAV; `moon test` + `moon run` on both targets). AvFormat
  MP4/MKV video muxing is covered by `AvFormat` package tests
  (`set_stream_video` / `copy_codec_parameters`).
- `.github/workflows/ci.yml` — Ubuntu 24.04 **and** macOS; native + js
  `--deny-warn` check/test for all seven libav\* packages; `examples/probe`;
  `examples/pipeline`; host `cc -Werror` of `wasm/mbt_ffmpeg_wasm.c` with
  `libavdevice` + `libavfilter` cflags; `node wasm/test-bridge.mjs`;
  `./scripts/check-tree.sh`.
- Docs (`README.md`, this file, `ARCHITECTURE.md`) — maturity table and
  the cross-platform matrix (macOS, iOS, Android, Linux, Web/Wasm).
- Wasm live-handle exports in `wasm/mbt_ffmpeg_wasm.c` covering AvUtil,
  AvCodec, AvFormat, SwScale, SwResample, AvFilter, **and AvDevice** —
  coordinator-owned, out of package-agent file boundaries. `wasm/test-bridge.mjs`
  enforces zero drift between `*_js.mbt` hooks, C exports, and `WASM_C_EXPORTS`.

Do **not** assert `SwResample.version_major() >= 5`: Ubuntu 24.04 CI
links libswresample **4.12** (FFmpeg 6.1), which already has
`swr_alloc_set_opts2`. The accepted floor is `>= 4`.
