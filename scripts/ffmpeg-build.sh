#!/usr/bin/env bash
# Unified check, test, build, and run CLI for mbt-ffmpeg.
#
# Usage:
#   ./scripts/ffmpeg-build.sh check [Pkg ...]
#   ./scripts/ffmpeg-build.sh test  [Pkg ...]
#   ./scripts/ffmpeg-build.sh run   <pkg_or_example> [-- args...]
#   ./scripts/ffmpeg-build.sh probe [media-file]
#   ./scripts/ffmpeg-build.sh generate   (header inventory; generator WIP)
#
# Builds must run inside the shared core workspace (or an ephemeral
# <task>-<MMDD> workspace) — see AGENTS.md "Workspace & Temporary Files".
# This script only forwards to a single `moon` process; it never loops
# per-package check/test invocations.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

# Best-effort pkg-config discovery for direct `moon` runs outside the
# prebuild hook (the hook itself re-discovers; see scripts/prebuild.mbtx).
if [[ -z "${FFMPEG_PKG_CONFIG_PATH:-}" ]]; then
  if command -v brew >/dev/null 2>&1; then
    _ffmpeg_prefix="$(brew --prefix ffmpeg 2>/dev/null || true)"
    if [[ -n "${_ffmpeg_prefix}" && -d "${_ffmpeg_prefix}/lib/pkgconfig" ]]; then
      export FFMPEG_PKG_CONFIG_PATH="${_ffmpeg_prefix}/lib/pkgconfig"
    fi
  fi
fi

# Default package set for whole-module check/test (linkable on this host).
ALL_PACKAGES="FfmpegRuntime AvUtil AvCodec AvFormat SwScale SwResample"

usage() {
  cat <<'EOF'
Usage:
  ./scripts/ffmpeg-build.sh <command> [args...]

Commands:
  check [Pkg ...]     One `moon check --deny-warn --target native` process
                      over the whole module (or named packages via -p).
  test [Pkg ...]      `moon test --target native` over named packages
                      (default: all linkable packages).
  run <path> [-- ..]  `moon run <path> --target native`.
  probe [file]        Generate a 1s 880Hz WAV fixture with the system
                      ffmpeg CLI (into scratchpad/) and run
                      examples/probe against it.
  generate            Print the libav* header inventory (function names per
                      header) used to seed manifests. The FfmpegTools
                      generator proper is a later milestone; see BUILD.md.
EOF
}

strip_pkg_prefix() {
  local p="$1"
  p="${p#opraying/ffmpeg/}"
  p="${p#ffmpeg/}"
  echo "${p}"
}

# `moon -p` filters are canonicalized relative to the MOON_WORK root, not
# the repo root, so a bare package name fails from an out-of-repo
# (ephemeral) workspace. Translate to a workspace-root-relative path.
pkg_filter() {
  local pkg_name="$1"
  if [[ -n "${MOON_WORK:-}" ]]; then
    local ws_root
    ws_root="$(cd "$(dirname "${MOON_WORK}")" && pwd)"
    if [[ "${ws_root}" != "${REPO_ROOT}" ]]; then
      python3 -c 'import os,sys; print(os.path.relpath(sys.argv[1], sys.argv[2]))' \
        "${REPO_ROOT}/${pkg_name}" "${ws_root}"
      return
    fi
  fi
  echo "${pkg_name}"
}

cmd_check() {
  if [[ $# -eq 0 ]]; then
    moon check --deny-warn --target native
  else
    local pkgs=()
    for p in "$@"; do pkgs+=(-p "$(pkg_filter "$(strip_pkg_prefix "$p")")"); done
    moon check --deny-warn --target native "${pkgs[@]}"
  fi
}

cmd_test() {
  local pkgs
  if [[ $# -gt 0 ]]; then pkgs="$*"; else pkgs="$ALL_PACKAGES"; fi
  local args=()
  for p in $pkgs; do args+=(-p "$(strip_pkg_prefix "$p")"); done
  moon test --target native "${args[@]}"
}

cmd_run() {
  local target="$1"; shift
  moon run "${target}" --target native -- "$@"
}

cmd_probe() {
  local fixture="${1:-scratchpad/tone.wav}"
  mkdir -p "$(dirname "${fixture}")"
  if ! command -v ffmpeg >/dev/null 2>&1; then
    echo "ffmpeg CLI not found on PATH; cannot generate probe fixture" >&2
    exit 1
  fi
  ffmpeg -y -v error -f lavfi -i "sine=frequency=880:duration=1" \
    -c:a pcm_s16le "${fixture}"
  # `moon run` executes from the workspace root, not the repo root:
  # hand the probe an absolute path.
  case "${fixture}" in
    /*) ;;
    *) fixture="$(pwd)/${fixture}" ;;
  esac
  cmd_run examples/probe "${fixture}"
}

cmd_generate() {
  local inc=""
  if [[ -n "${FFMPEG_PKG_CONFIG_PATH:-}" ]]; then
    inc="$(PKG_CONFIG_PATH="${FFMPEG_PKG_CONFIG_PATH}" pkg-config --cflags libavutil 2>/dev/null | sed -n 's/.*-I\([^ ]*\).*/\1/p' | head -1)"
  fi
  if [[ -z "${inc}" ]] && command -v brew >/dev/null 2>&1; then
    inc="$(brew --prefix ffmpeg 2>/dev/null || true)/include"
  fi
  if [[ -z "${inc}" || ! -d "${inc}" ]]; then
    echo "libav* headers not found (set FFMPEG_PKG_CONFIG_PATH); see BUILD.md" >&2
    exit 1
  fi
  scripts/inventory-headers.sh "${inc}"
}

if [[ $# -eq 0 ]]; then usage; exit 1; fi
CMD="$1"; shift
case "${CMD}" in
  check) cmd_check "$@" ;;
  test) cmd_test "$@" ;;
  run) cmd_run "$@" ;;
  probe) cmd_probe "$@" ;;
  generate) cmd_generate "$@" ;;
  -h|--help|help) usage ;;
  *) echo "unknown command: ${CMD}" >&2; usage; exit 1 ;;
esac
