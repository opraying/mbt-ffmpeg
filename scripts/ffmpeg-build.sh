#!/usr/bin/env bash
# Unified check, test, build, and run CLI for mbt-ffmpeg (native + js).
#
# Usage:
#   ./scripts/ffmpeg-build.sh check [Pkg ...]     # native check (--deny-warn)
#   ./scripts/ffmpeg-build.sh test  [Pkg ...]     # native test
#   ./scripts/ffmpeg-build.sh check-js            # js check (--deny-warn)
#   ./scripts/ffmpeg-build.sh test-js [Pkg ...]   # js test
#   ./scripts/ffmpeg-build.sh run   <pkg_or_example> [-- args...]
#   ./scripts/ffmpeg-build.sh probe [media-file]
#   ./scripts/ffmpeg-build.sh generate
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

if [[ -z "${FFMPEG_PKG_CONFIG_PATH:-}" && -z "${FFMPEG_PREFIX:-}" ]]; then
  if command -v brew >/dev/null 2>&1; then
    _ffmpeg_prefix="$(brew --prefix ffmpeg 2>/dev/null || true)"
    if [[ -n "${_ffmpeg_prefix}" && -d "${_ffmpeg_prefix}/lib/pkgconfig" ]]; then
      export FFMPEG_PKG_CONFIG_PATH="${_ffmpeg_prefix}/lib/pkgconfig"
    fi
  fi
fi

ALL_PACKAGES="FfmpegRuntime AvUtil AvCodec AvFormat SwScale SwResample AvFilter AvDevice"

usage() {
  cat <<'EOF'
Usage:
  ./scripts/ffmpeg-build.sh <command> [args...]

Commands:
  check [Pkg ...]     One 'moon check --deny-warn --target native' process
  test [Pkg ...]      'moon test --target native' over named packages
  check-js            One 'moon check --deny-warn --target js' process
  test-js [Pkg ...]   'moon test --target js' over named packages
  run <path> [-- ..]  'moon run <path> --target native'
  probe [file]        Generate a 1s 880Hz WAV fixture and run examples/pipeline
  generate            Print libav* header inventory
EOF
}

strip_pkg_prefix() {
  local p="$1"
  p="${p#opraying/ffmpeg/}"
  p="${p#ffmpeg/}"
  echo "${p}"
}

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
  for p in $pkgs; do args+=(-p "opraying/ffmpeg/$(strip_pkg_prefix "$p")"); done
  moon test --target native "${args[@]}"
}

cmd_check_js() {
  moon check --deny-warn --target js
}

cmd_test_js() {
  local pkgs
  if [[ $# -gt 0 ]]; then pkgs="$*"; else pkgs="$ALL_PACKAGES"; fi
  local args=()
  for p in $pkgs; do args+=(-p "opraying/ffmpeg/$(strip_pkg_prefix "$p")"); done
  moon test --target js "${args[@]}"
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
  case "${fixture}" in
    /*) ;;
    *) fixture="$(pwd)/${fixture}" ;;
  esac
  cmd_run examples/pipeline "${fixture}"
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
  check-js) cmd_check_js ;;
  test-js) cmd_test_js "$@" ;;
  run) cmd_run "$@" ;;
  probe) cmd_probe "$@" ;;
  generate) cmd_generate "$@" ;;
  -h|--help|help) usage ;;
  *) echo "unknown command: ${CMD}" >&2; usage; exit 1 ;;
esac
