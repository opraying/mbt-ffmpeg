# ffmpeg (`mbt-ffmpeg`)

MoonBit bindings for FFmpeg's libav* C libraries, module `opraying/ffmpeg`, **native-only** (`supported_targets = "native"`; FFmpeg has no JS/Wasm target). Per-package pkg-config link flags are injected by `scripts/prebuild.mbtx` from `generated/<Pkg>/link.json` — never write `-lavcodec`, Homebrew prefixes, or any machine-local path into `moon.pkg`. Consumers need FFmpeg development libraries discoverable by `pkg-config` (Homebrew `ffmpeg`, Nix dev shell, or system `-dev` packages; see `BUILD.md`).

## Layout

| Path | Role |
| --- | --- |
| `FfmpegRuntime/` | Hand-written shared runtime: `FFmpegError`, `av_strerror`, C helpers (bytes access, cstring copy, path conversion) linked by every package's glue |
| `AvUtil/` `AvCodec/` `AvFormat/` | One package per libav* library (`libavutil`, `libavcodec`, `libavformat`); `AvFilter/`, `SwScale/`, `SwResample/`, `AvDevice/` follow in PORTING order |
| `<Pkg>/*.generated.{mbt,c}` | Generated facades from `FfmpegTools` manifests (tracked symlinks into `generated/`); day-one handwritten slices live in `avutil.mbt` / `avcodec.mbt` / `avformat.mbt` + `glue.c` until the generator lands — never hand-edit a `*.generated.*` file |
| `<Pkg>/*.mbt` overlays | Hand-written idiomatic API next to `moon.pkg`, tagged `/// - **Overlay**: <role>`; generators never overwrite them |
| `FfmpegTools/` | Header/manifest generator (milestone 2); `scripts/inventory-headers.sh` seeds manifests today |
| `generated/<Pkg>/link.json` | Per-package `pkg_config` modules read by `scripts/prebuild.mbtx`; ships in the registry archive |
| `examples/probe/` | ffprobe-style smoke executable (versions + stream listing) |
| `scripts/` | `ffmpeg-build.sh` (single-process check/test/run/probe/generate), `prebuild.mbtx`, `check-tree.sh`, `inventory-headers.sh` |
| `docs/` | `ARCHITECTURE.md` (ownership/ABI model, rust-ffmpeg & ffmpeg-mbt references), `PORTING.md` (parallel sub-agent protocol) |
| `BUILD.md`, `README.md` | Build cookbook and human introduction |

## Invariants

- **FFI ownership**: `AVFormatContext`/`AVCodecContext`/`AVFrame`/`AVPacket`/buffers are GC-tracked external-object handles (never `#external` — that suppresses the decref running the finalizer). Finalizers are Class A only: direct non-blocking `avformat_close_input`/`avcodec_free_context`/`av_frame_free`-style calls, no GIL release, no MoonBit upcall, no blocking I/O. Every `extern "C"` GC parameter carries `#borrow(...)`/`#owned(...)`; borrowed `Bytes` are read via `mbt_ffmpeg_bytes_ptr/len` and never retained or mutated in C. Struct fields are read in C glue accessors, never via a MoonBit-side struct layout (libav layouts vary by version/ABI).
- **Errors**: fallible APIs raise `FFmpegError(code, message)` (`pub(all) suberror`, code is the raw negative `AVERROR`); `check` encodes the `< 0` libav contract. C strings cross into MoonBit only as copied `Bytes` (`mbt_ffmpeg_copy_cstring`); libav-owned strings are never freed by us or exposed by pointer. Paths are UTF-8 `Bytes` without interior NUL (rejected with `EINVAL`) until the String overlay lands.
- **Inline/variadic/macro APIs cannot link directly** (e.g. `av_rescale_q` is `static inline`): triage as glue-shim entries in the package manifest, never as direct externs. See `docs/PORTING.md` skip triage.
- **Single-process checking & loop bans**: always `./scripts/ffmpeg-build.sh check|test` (one `moon` process). Never loop `for p in ...; moon check "$p"`, never `rm -rf _build`/`_cache` as a first move (use `--force`-style cache bypass via `moon` flags), never run a full test sweep per file save.
- **No machine-local paths or credentials**: resolve FFmpeg via `pkg-config` candidates in the prebuild (`FFMPEG_PKG_CONFIG_PATH`, `brew --prefix ffmpeg`, standard prefixes, Nix/system paths). `check-tree.sh` bans user-home and Nix-store paths in committed sources.
- **Zero hardcoded machine paths in `moon.mod`/`moon.pkg`/`AGENTS.md`**; registry pins live only in `moon.mod` (here: none — `moonbitlang/core` only).
- **No Rust dependency**: rust-ffmpeg is a reference for API shape only. Nothing here calls rustc/bindgen or vendors Rust sources; generated facades come from C headers via `FfmpegTools` (same convention as mbt-objc2/mbt-linux/mbt-win32).

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R1 | Inner loop: one package after edit | `./scripts/ffmpeg-build.sh check <Pkg>` then `test <Pkg>` | per-package `moon check` loop; bare whole-module `moon test` per save |
| R2 | Regenerate / stamp all packages | `./scripts/ffmpeg-build.sh generate` (inventory today; `FfmpegTools` later) then `check` | deleting caches first |
| R3 | Whole-module 0-warning check | `./scripts/ffmpeg-build.sh check` | `for p in ...; moon check` |
| R4 | Unit tests | `./scripts/ffmpeg-build.sh test [Pkg ...]` | bare `moon test` without `--target native` |
| R5 | Tree invariants | `./scripts/check-tree.sh` | skipping after touching `generated/*/link.json` or scripts |
| R6 | Full CI gate (**once** at end) | `./scripts/ci.sh` (check + test + tree + probe) | running `ci.sh` per save; hand-running the probe binary from a guessed `_build` path |
| R7 | Consumer SDK tarball | mbt-workspace milestone flow (see `BUILD.md`) | manual `moon publish` / version bumps |
| R14 | Bypass generate caches | `./scripts/ffmpeg-build.sh generate --force` (once `FfmpegTools` lands; today: re-run `generate` — it is a pure inventory read) | deleting `_build` / `_cache` first |
| R15 | Targeted refresh | `./scripts/ffmpeg-build.sh check <Pkg>` then `test <Pkg>` | full regenerate for a one-package edit |

## Guardrails

- **Generated bindings**: once `FfmpegTools` lands, stubs live in `generated/` (symlinked `<Pkg>/*.generated.*`, mbt-objc2/mbt-linux pattern). Never edit generated files by hand; fix the manifest/generator, regenerate, and keep `generated/<Pkg>/link.json` in sync (`check-tree.sh`).
- **Write-if-changed**: generators/formatters only write when content differs and preserve `<Pkg>/*.generated.*` symlinks (`readlink` check) so warm `moon check` stays incremental. Stamps/caches stay intact; bypass with `--force` (R14), never by deleting cache dirs.
- **Regression check**: after editing `scripts/prebuild.mbtx`, `FfmpegTools`, or `FfmpegRuntime`, re-run `./scripts/ci.sh` (R6) plus `check`/`test` for every already-accepted package — a runtime/tools lift rewrites everyone's glue. Then run `../../mbt-platforms/verify-script-ux.sh` and `../../mbt-platforms/bench-platforms.py --only ffmpeg` (paths relative to a platforms checkout) when script UX changes.
- **Port-status markers**: every package file head carries `// port-status: smoke|accepted`; `accepted` requires the package's upstream-derived tests passing (see `docs/PORTING.md`), not just compilation.

## Workspace & Temporary Files

- **Shared workspace (core-only default)**: build/test only via `source "$HOME/.cache/mbt/workspaces/core/env.sh"` (one shared `_build/` + ccache). `opraying/ffmpeg` is registered in the `mbt-platforms` + `mbt-workspace` catalogs (ffi ring); regenerate core with `mbt-workspace ws init` if it reports a missing member — never abandon core for an ad-hoc workspace, and never leave in-repo `_build/`, `.mooncakes/`, or a stray `moon.work` (`mbt-workspace ws hygiene --clean`).
- **Ephemeral workspaces (exception, must expire)**: allowed ONLY for a custom member subset or parallel-session isolation, named `$HOME/.cache/mbt/workspaces/<task>-<MMDD>` or `scratchpad/<task>-ws-<MMDD>`, deleted at task end (backstop: `mbt-workspace ws gc --clean`, 48h; `core` never collected). Parallel porting sub-agents each use their own ephemeral workspace or package-scoped commands from the shared core env — never a shared in-repo `_build`.
- **Temp files (`scratchpad/`)**: probes, fixtures, logs, and inventory dumps go to `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`. Never commit or import it.
- **Task-end cleanup contract (proof-only retention)**: delete every workspace/`_build`/trial dir you created, run `mbt-workspace ws hygiene --clean`, retain only acceptance proof under `scratchpad/proofs/<MMDD>-<task>/` (≤20 files, ≤50 MB), and carry the `Cleanup: deleted <dirs>; proofs retained at <path> (<n> files, <size>)` line in the final reply.
- **Recovery**: missing member → re-run `mbt-workspace ws init`; isolated branch build → `mbt-workspace ws init --workspace-dir "$HOME/.cache/mbt/workspaces/<branch>-<MMDD>" --override opraying/ffmpeg=<dir>` (ephemeral: delete at task end).

## Development & Release Workflow

- **Daily loop**: load workspace env → edit → `./scripts/ffmpeg-build.sh check|test` → `moon info` (sync `pkg.generated.mbti`, tracked) → `moon fmt` on touched files → commit with Conventional Commits (`feat:`, `fix:`, `feat!:` for public API changes, `docs:`/`test:` for non-release).
- **No manual versioning**: never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually; milestones are automated by `mbt-workspace` (see `../mbt-workspace/RELEASE_FLOW.md` from a Workspace checkout). Keep `.moonignore` / prebuild clean (`mbt-workspace ci package-audit`).
- **Parallel porting**: one package per sub-agent, following `docs/PORTING.md` exactly (manifest → generate → triage skips → overlay → tests → `port-status: accepted`). Agents never edit another package's files or shared `FfmpegRuntime`/`FfmpegTools` without a coordinator lift.
- **App packaging (`mx`)**: end-user app packaging/signing is `mx` (`opraying/xtool`) via `mx.jsonc` — never hand-assemble bundles; FFmpeg libraries are linked, not bundled, by this module.

## Platform Notes

- **Host needs FFmpeg dev libraries**: macOS `brew install ffmpeg` (9.x here: libavutil 61 / libavcodec 63), Linux `libavcodec-dev libavformat-dev libavutil-dev libavfilter-dev libswscale-dev libswresample-dev`, or a Nix dev shell exposing the `.pc` files. Without them the prebuild emits `FFMPEG_FOUND=0` and linking fails with undefined `av_*` symbols (by design — see `BUILD.md`).
- **Windows**: discovery is a silent no-op today (future: vcpkg/NuGet prefix via `FFMPEG_PKG_CONFIG_PATH`). ABI: libavstruct layouts are never trusted from MoonBit (C accessors only), so x86_64/ARM64 differences stay in glue.
- **Licensing**: bindings are Apache-2.0 (repo `LICENSE`); FFmpeg itself is LGPLv2.1+ (GPLv3 if built `--enable-gpl` as Homebrew's is). Linking is the consumer's compliance surface — the same posture as rust-ffmpeg.
