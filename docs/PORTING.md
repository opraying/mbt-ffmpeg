# Porting protocol: parallel per-library milestones

This repo is built by many sub-agents in parallel, **one package per
agent**, after the infrastructure in `AGENTS.md`/`BUILD.md` exists. This
card is the whole protocol (modelled on `mbt-objc2`'s `port-package.md`).
A porting agent ports **exactly one** `Av*`/`Sw*` package, then stops.

## Package order and dependencies

| # | Package | C library | Depends on | State |
| --- | --- | --- | --- | --- |
| 0 | `FfmpegRuntime` | — (shared) | libavutil (error strings) | accepted (bootstrap) |
| 1 | `AvUtil` | libavutil | FfmpegRuntime | **accepted** (Frame/Rational/Dictionary) |
| 2 | `AvCodec` | libavcodec | AvUtil, FfmpegRuntime | decode milestone (smoke; CodecParameters-from-stream + encoder pending) |
| 3 | `AvFormat` | libavformat | AvCodec, AvUtil | read milestone (smoke; custom AVIO + muxing pending) |
| 4 | `SwScale` | libswscale | AvUtil | created (smoke; pixel-value verify + dynamic sws API pending) |
| 5 | `SwResample` | libswresample | AvUtil | created (smoke; `prepare_audio_frame` lift to AvUtil pending) |
| 6 | `AvFilter` | libavfilter | AvFormat, AvCodec, AvUtil | not started |
| 7 | `AvDevice` | libavdevice | AvFormat, AvCodec | not started (optional) |

Agents for #4/#5 may run once #1 is accepted; #6 needs #2+#3 accepted.

**Coordinator step 0 (before the first generated package):** create
branch `ffmpeg` in `opraying/mbt-generated`, push it, add it here as a
submodule (`generated/`), and move stub generation into it — symlinks +
pointer bumps per regenerate (`docs/ARCHITECTURE.md` "Generated-submodule
decision"). Package agents never touch the submodule pointer.
The coordinator owns `FfmpegRuntime/`, `FfmpegTools/`, `scripts/`,
catalogs, and `moon.mod` — package agents never edit those; shared holes
are reported to the coordinator, who lifts them once.

## This turn (per package)

1. **Inventory.** Run `./scripts/ffmpeg-build.sh generate` (header
   inventory) and read the package's public headers under the discovered
   include dir (`ffmpeg -version` prefix / `pkg-config --cflags`). Open
   the current `<Pkg>/` slice (`*.mbt`, `glue.c`, `*_test.mbt`) and
   `generated/<Pkg>/link.json`.
2. **Manifest + generate.** Extend the package manifest (owned by
   `FfmpegTools` once it lands; until then the hand-written slice files
   *are* the manifest output — keep the generated shape). Emit/update
   `<Pkg>/*.generated.*` (never hand-edit) and keep
   `generated/<Pkg>/link.json` in sync. Triage every skipped header entry:
   - **Cannot** — variadic macros, `static inline` with struct-by-value
     returns that cannot be shimmed safely, function-like macros: leave
     skipped, record why in the package README/overlay comment.
   - **Not yet** — plain exported function whose shape the generator
     cannot emit yet (pointer-out-params, callbacks, mixed structs):
     extend the generator/glue pattern *in the coordinator-owned tools*
     via a lift request; do not hand-roll a one-off in the package.
   - **Glue** — `static inline` (e.g. `av_rescale_q`), string copies,
     field accessors, nullable-handle wrapping: emit a `glue.c` shim
     following `AvFormat/glue.c` exactly (external-object handles,
     `Nullable*` adopt, `FixedArray[Int32]` error out-channel).
3. **Overlay.** Write the idiomatic API in hand-written `<Pkg>/*.mbt`
   (tagged `/// - **Overlay**: <role>`): builders where rust-ffmpeg has
   builders, explicit `close()`/`free()` next to every RAII handle,
   `FFmpegError` raising (never negative-code leakage except `code`).
   Public signatures must not expose raw pointers: borrowed C pointers
   become handles or `Bytes`/`String` values at the boundary.
   Mirror rust-ffmpeg's safe layer, not a flat 1:1 dump: `Drop`-owned
   handles, typestate for codec contexts (`Opened` gating
   send/receive), typed frame newtypes (`Video`/`Audio`), and a
   borrowed/owning constructor pair (`wrap`/`empty`) per handle.
4. **Tests.** Port the interesting cases: upstream header examples,
   rust-ffmpeg test scenarios (decode a generated WAV/MP4 fixture,
   probe streams, rescale/filter round-trips), and error paths (missing
   file, bad codec id, EOF-as-value). Fixtures are generated into
   `scratchpad/` by the test script or committed as tiny generated media
   under `<Pkg>/testdata/` — never download media. Set
   `// port-status: accepted` only when these pass; `smoke` means
   "compiles + version/probe checks only".
5. **Lift, don't copy.** If the same workaround appears twice, stop and
   lift it into `FfmpegRuntime`/`FfmpegTools` (coordinator). Regression
   set = every already-accepted package: re-run their `check`/`test`
   after any shared change (see verifier below).
6. **Self-check this package, then exit.** Commands (repo root, core env
   sourced; ephemeral `<task>-<MMDD>` workspace only for isolation):

```bash
./scripts/ffmpeg-build.sh check <Pkg>
./scripts/ffmpeg-build.sh test <Pkg>
./scripts/check-tree.sh
./scripts/ffmpeg-build.sh probe   # after runtime/tools/prebuild changes
moon fmt && moon info --target native   # sync pkg.generated.mbti
```

Never bare-loop `moon check` per package, never `rm -rf _build` as a
first move, never run the whole-module test sweep per save. Exit with a
short report: manifest counts (direct/glue/Cannot/Not-yet), tests added,
`port-status` claimed, and any lift requests for the coordinator.

## Parallel-agent ground rules

- One agent = one package directory (+ its `generated/<Pkg>/`). No agent
  edits another package, `FfmpegRuntime`, `FfmpegTools`, `scripts/`, or
  catalogs.
- Each agent builds via the shared core env with package-scoped commands,
  or its own ephemeral workspace `scratchpad/<task>-ws-<MMDD>`; never a
  shared in-repo `_build`, never a stray `moon.work` in the repo.
- Scratch fixtures/logs live in `scratchpad/`; acceptance proof retained
  per the cleanup contract in `AGENTS.md` (≤20 files / ≤50 MB under
  `scratchpad/proofs/<MMDD>-<task>/`), workspace deleted at task end.
- Version skew is explicit: record the host FFmpeg/libav versions tested
  (`ffmpeg -version`, `pkg-config --modversion`) in the exit report.
