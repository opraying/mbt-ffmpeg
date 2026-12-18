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
| 2 | `AvCodec` | `libavcodec` | AvUtil, FfmpegRuntime | smoke (`native+js`) | **YES — dispatch now** (encode + CodecParameters + JS/Wasm wiring) |
| 3 | `AvFormat` | `libavformat` | AvCodec, AvUtil | smoke (`native+js`) | **YES — dispatch now** (muxing + custom AVIO + JS/Wasm wiring) |
| 4 | `SwScale` | `libswscale` | AvUtil | smoke (`native+js`) | **YES — dispatch now** (pixel-value verification + dynamic API + JS/Wasm wiring) |
| 5 | `SwResample` | `libswresample` | AvUtil | smoke (`native+js`) | **YES — dispatch now** (audio frame lift + full tests + JS/Wasm wiring) |
| 6 | `AvFilter` | `libavfilter` | AvFormat, AvCodec, AvUtil | not started | After #2 + #3 accepted |
| 7 | `AvDevice` | `libavdevice` | AvFormat, AvCodec | not started (optional, native-only device capture) | After #3 accepted |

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
- Coordinator owns `FfmpegRuntime/`, `wasm/`, `scripts/`, `moon.mod`, and `.github/`.
- Use the shared core workspace (`source "$HOME/.cache/mbt/workspaces/core/env.sh"`) or an ephemeral `scratchpad/<task>-ws-<MMDD>` workspace (deleted at task end).
