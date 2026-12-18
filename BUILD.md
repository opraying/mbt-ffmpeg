# Building `opraying/ffmpeg`

## Host requirements

FFmpeg development libraries discoverable by `pkg-config`:

| Host | Install | `.pc` location |
| --- | --- | --- |
| macOS (Homebrew) | `brew install ffmpeg` | `$(brew --prefix ffmpeg)/lib/pkgconfig` (auto-discovered) |
| Linux (Debian/Ubuntu) | `apt install libavcodec-dev libavformat-dev libavutil-dev libavfilter-dev libavdevice-dev libswscale-dev libswresample-dev` | `/usr/lib/x86_64-linux-gnu/pkgconfig` etc. |
| Nix | dev shell with `ffmpeg.dev` / `pkg-config` | via `$PKG_CONFIG_PATH` |

Discovery order (in `scripts/prebuild.mbtx`): `$FFMPEG_PKG_CONFIG_PATH`,
`$PKG_CONFIG_PATH` entries, `brew --prefix ffmpeg`, standard Homebrew
prefixes, standard system prefixes, then `pkg-config` defaults. Override
anything with `FFMPEG_PKG_CONFIG_PATH=/path/to/pkgconfig-dir`.

If nothing is found, the prebuild emits `FFMPEG_FOUND=0`, prints a warning
on stderr, and the link step fails with undefined `av_*` symbols. That is
deliberate: pure `moon check` still works, and the failure mode names the
missing dependency instead of a cryptic prebuild crash.

## Workspace

Build inside the shared core workspace (never standalone inside the repo):

```bash
source "$HOME/.cache/mbt/workspaces/core/env.sh"
```

`opraying/ffmpeg` is registered in the `mbt-platforms` and
`mbt-workspace` catalogs (ffi ring). If core reports a missing member,
regenerate it (`mbt-workspace ws init` self-heals). For an isolated
member subset or parallel-session work use a named ephemeral workspace
(`scratchpad/<task>-ws-<MMDD>`) and delete it at task end.

## Commands (from repo root)

```bash
./scripts/ffmpeg-build.sh check                 # whole module, 0 warnings
./scripts/ffmpeg-build.sh check AvFormat        # one package (+ deps)
./scripts/ffmpeg-build.sh test                  # all linkable packages
./scripts/ffmpeg-build.sh test AvUtil           # one package
./scripts/ffmpeg-build.sh probe                 # end-to-end fixture + probe example
./scripts/ffmpeg-build.sh run examples/pipeline -- /path/to/media.wav
./scripts/ffmpeg-build.sh generate              # header inventory (generator WIP)
./scripts/check-tree.sh                         # link.json / path hygiene
./scripts/check-asan.sh                         # ASan/LSan (or Valgrind) C-ABI + pipeline
./scripts/build-ffmpeg.sh windows-x86_64        # LGPL MinGW/Zig-CC prefix
moon fmt                                        # format touched files
moon info --target native                       # refresh pkg.generated.mbti
```

`probe` generates a 1-second 880 Hz WAV with the system `ffmpeg` CLI into
`scratchpad/tone.wav` and runs `examples/pipeline <fixture>`, which prints linked
libav versions/configuration and the file's streams/durations.

Expected probe output (Homebrew FFmpeg 9.1):

```
libavutil=61.19.100 libavcodec=63.24.100
configuration=--prefix=/opt/homebrew/Cellar/ffmpeg/9.1 ...
streams=1
stream[0] codec=pcm_s16le duration_us=44100
duration_us=1000000
probe ok
```

## Shipping

- Registry archive contents are governed by `.moonignore`: `moon.mod`,
  `README.md`, `CHANGELOG.md`, `AGENTS.public.md` (promoted to `AGENTS.md`
  at publish), `LICENSE`, package sources, `generated/*/link.json`, and
  `scripts/prebuild.mbtx` ship; `docs/`, `examples/`, `FfmpegTools/`, dev
  scripts, and `scratchpad/` do not.
- `scripts/prebuild.mbtx` **must ship**: moon compiles and runs it for
  every consumer build to inject `pkg-config` link flags and
  `FFMPEG_STUB_CC_FLAGS`. Never move link flags into `moon.pkg`.
- No manual version bumps or `moon publish`: milestones are automated by
  `mbt-workspace` (see `../mbt-workspace/RELEASE_FLOW.md` from a Workspace
  checkout). Consumer acceptance: a scratch consumer module importing
  `opraying/ffmpeg/AvFormat` must `moon check`/`moon test` clean with
  only the host's pkg-config discovery (no `FFMPEG_PKG_CONFIG_PATH` set
  on macOS/Homebrew).
