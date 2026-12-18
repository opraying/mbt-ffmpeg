# ffmpeg (`mbt-ffmpeg`)

Cross-platform MoonBit bindings for FFmpeg's libav* C libraries, module `opraying/ffmpeg`, **`supported_targets = "native+js"`** (macOS, iOS, Android, Linux native + Web/Wasm via JS target). Per-package link flags are injected by `scripts/prebuild.mbtx` from `generated/<Pkg>/link.json` (host `pkg-config` by default, or `FFMPEG_TARGET` / `FFMPEG_PREFIX` LGPL slices; no-op on `js`) — never write `-lavcodec`, Homebrew prefixes, or any machine-local path into `moon.pkg`.

## Layout

| Path | Role |
| --- | --- |
| `FfmpegRuntime/` | Shared runtime (`native+js`): `FFmpegError`, `ErrorKind`, canonical `AVERROR_*`, native C helpers (`runtime.c`), and JS/Wasm bridge (`runtime_js.mbt`) |
| `AvUtil/` `AvCodec/` `AvFormat/` `SwScale/` `SwResample/` `AvFilter/` `AvDevice/` | One `native+js` package per libav* library: shared `<pkg>.mbt` + `<pkg>_native.mbt` + `glue.c` + `<pkg>_js.mbt` |
| `wasm/` | Emscripten C-ABI bridge (`mbt_ffmpeg_wasm.c`) + ES module loader (`bridge.mjs`) for the `js` target |
| `generated/<Pkg>/link.json` | Per-package `pkg_config`, `static_libs`, `apple_frameworks`, `android_libs` read by `scripts/prebuild.mbtx`; ships in the registry archive |
| `scripts/` | `ffmpeg-build.sh` (native + js check/test/run/probe), `prebuild.mbtx`, `build-ffmpeg.sh` (reproducible LGPL cross-builds), `check-tree.sh`, `ci.sh`, `inventory-headers.sh` |
| `docs/` | `ARCHITECTURE.md` (native+js ownership/ABI/cross-platform model), `PORTING.md` (Phase 2 parallel sub-agent protocol) |
| `BUILD.md`, `README.md` | Build cookbook and human introduction |

## Invariants

- **FFI ownership**: Native handles (`FormatContext`/`CodecContext`/`Frame`/`Packet`/`SwsContext`/`SwrContext`/`Dictionary`) are GC-tracked external-object payloads (never `#external` for owning handles) with Class-A finalizers and idempotent `close()`. Every `extern "C"` GC parameter carries `#borrow(...)`/`#owned(...)`. Struct fields are read only in C glue accessors.
- **No raw pointers in public API**: Public signatures must never expose `#external` raw pointer types (`FrameRawPtr`/`PacketRawPtr` are strictly `priv` in `*_native.mbt`). Frame plane data crosses via safe `Bytes` (`has_plane`, `plane_bytes`, `copy_plane_from`).
- **Native + JS API parity**: Every package compiles cleanly with `--deny-warn` on both `--target native` and `--target js` with identical public signatures. Uninitialized JS/Wasm C-backed operations raise `FFmpegError::not_initialized(...)`.
- **Errors**: Fallible APIs raise `FFmpegError(code~, message~)` with `ErrorKind` classification (`Eof`, `Again`, `NotInitialized`, etc.). EOF and EAGAIN are values in streaming overlays (`ReceiveOutcome`, `read_packet -> Packet?`), not errors.
- **LGPL hygiene**: `scripts/build-ffmpeg.sh` always passes `--disable-gpl --disable-nonfree`.
- **Single-process checking & loop bans**: Always `./scripts/ffmpeg-build.sh check|test|check-js|test-js`. Never loop `for p in ...; moon check "$p"`, never `rm -rf _build` as a first move.
- **No machine-local paths or credentials**: `check-tree.sh` bans user-home and Nix-store paths in committed sources.
- **No Rust dependency**: `rust-ffmpeg` is a reference for API shape only.

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R1 | Inner loop: one package after edit | `./scripts/ffmpeg-build.sh check <Pkg>` then `test <Pkg>` | per-package `moon check` loop |
| R2 | JS target check + test | `./scripts/ffmpeg-build.sh check-js` then `test-js [Pkg ...]` | skipping JS checks after editing public APIs |
| R3 | Whole-module 0-warning native check | `./scripts/ffmpeg-build.sh check` | `for p in ...; moon check` |
| R4 | Native unit tests | `./scripts/ffmpeg-build.sh test [Pkg ...]` | bare `moon test` without package filter |
| R5 | Tree invariants | `./scripts/check-tree.sh` | skipping after touching `generated/*/link.json` or scripts |
| R6 | Full CI gate (**once** at end) | `./scripts/ci.sh` (tree + native check/test/pipeline + js check/test) | running `ci.sh` per save |
| R7 | Cross-platform LGPL FFmpeg build | `./scripts/build-ffmpeg.sh <target>` | compiling with `--enable-gpl` |
| R14 | Bypass generate caches | `./scripts/ffmpeg-build.sh generate` | deleting `_build` / `_cache` first |
| R15 | Targeted refresh | `./scripts/ffmpeg-build.sh check <Pkg>` then `test <Pkg>` | full regenerate for a one-package edit |

## Guardrails

- **Write-if-changed**: Generators/formatters only write when content differs and preserve incremental `moon check`.
- **Regression check**: After editing `scripts/prebuild.mbtx`, `FfmpegRuntime`, or `wasm/`, re-run `./scripts/ci.sh` (R6).
- **Port-status markers**: Every package carries `// port-status: smoke|accepted`; `accepted` requires both native and JS tests passing.

## Workspace & Temporary Files

- **Shared workspace (core-only default)**: build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"` (one shared `_build/` + ccache). Never leave in-repo `_build/`, `.mooncakes/`, or a stray `moon.work` (`mbt-workspace ws hygiene --clean`).
- **Ephemeral workspaces (exception, must expire)**: allowed ONLY for parallel-session isolation, named `$HOME/.cache/mbt/workspaces/<task>-<MMDD>` or `scratchpad/<task>-ws-<MMDD>`, deleted at task end (backstop: `mbt-workspace ws gc --clean`, 48h).
- **Temp files (`scratchpad/`)**: probes, fixtures, build trees, and logs go to `scratchpad/` — never `/tmp`, `$TMPDIR`, or `$HOME`.
- **Task-end cleanup contract (proof-only retention)**: delete every workspace/`_build`/trial dir you created, run `mbt-workspace ws hygiene --clean`, retain only acceptance proof under `scratchpad/proofs/<MMDD>-<task>/` (≤20 files, ≤50 MB), and carry the `Cleanup: deleted <dirs>; proofs retained at <path> (<n> files, <size>)` line in the final reply.

## Development & Release Workflow

- **Hybrid FFI codegen**: mechanical FFmpeg constants, 1:1 struct field accessors, and `wasm/exports.generated.mjs` are generated from `ffi-spec.json` via `python3 scripts/gen-ffi.py` (CI runs `python3 scripts/gen-ffi.py --check --verify-headers` before `python3 scripts/check-abi.py`). Keep ownership/refcount/finalizer/zero-copy/AVIO callback glue hand-written.
- **Daily loop**: load workspace env → edit → `./scripts/ffmpeg-build.sh check|test|check-js|test-js` → `moon info --target native` → `moon fmt` → Conventional Commits.
- **Parallel porting (Phase 2)**: one package per sub-agent following `docs/PORTING.md` (both `*_native.mbt` + `glue.c` and `*_js.mbt` + `wasm/` exports).
- **App packaging (`mx`)**: end-user macOS/iOS/Android/Web packaging is handled by `mx` (`opraying/xtool`).
