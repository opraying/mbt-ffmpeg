#!/usr/bin/env bash
# Reproducible LGPL-only FFmpeg cross-compilation script for opraying/ffmpeg.
#
# Strictly LGPL-2.1+ (NO --enable-gpl, NO --enable-nonfree).
# Produces self-contained static prefixes under vendor/<target>/ plus a
# SHA-256 manifest (vendor/<target>/manifest.json).
#
# Usage:
#   ./scripts/build-ffmpeg.sh <target> [--ffmpeg-src <dir>] [--version <ver>]
#
# Supported targets:
#   macos-arm64
#   ios-arm64
#   ios-sim-arm64
#   android-arm64
#   android-armv7
#   android-x86_64
#   wasm
#   windows-x86_64
#   windows-arm64
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

FFMPEG_VERSION="${FFMPEG_VERSION:-7.1.1}"
FFMPEG_SRC=""
TARGET=""

usage() {
  cat <<'EOF'
Usage: ./scripts/build-ffmpeg.sh <target> [--ffmpeg-src <dir>] [--version <ver>]

Targets:
  macos-arm64      macOS Apple Silicon static LGPL build (VideoToolbox/AudioToolbox)
  ios-arm64        iOS device arm64 static LGPL build (iOS 17.0+, VideoToolbox)
  ios-sim-arm64    iOS Simulator arm64 static LGPL build (iOS 17.0+)
  android-arm64    Android arm64-v8a static LGPL build (NDK API 24+, 16KB pages)
  android-armv7    Android armeabi-v7a static LGPL build (NDK API 24+, 16KB pages)
  android-x86_64   Android x86_64 static LGPL build (NDK API 24+, 16KB pages)
  wasm             WebAssembly LGPL build via Emscripten (emcc -> mbt_ffmpeg.mjs/.wasm)
  windows-x86_64   Windows x86_64 MinGW/Zig-CC static LGPL build
  windows-arm64    Windows ARM64 MinGW/Zig-CC static LGPL build
EOF
}

if [[ $# -lt 1 ]]; then usage; exit 1; fi
TARGET="$1"; shift
while [[ $# -gt 0 ]]; do
  case "$1" in
    --ffmpeg-src) FFMPEG_SRC="$2"; shift 2 ;;
    --version) FFMPEG_VERSION="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown arg: $1" >&2; usage; exit 1 ;;
  esac
done

JOBS="$(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 4)"
WORK_DIR="${REPO_ROOT}/scratchpad/ffmpeg-build-${TARGET}"
OUT_PREFIX="${FFMPEG_PREFIX:-${REPO_ROOT}/vendor/${TARGET}}"
mkdir -p "${WORK_DIR}" "${OUT_PREFIX}"

ensure_ffmpeg_src() {
  if [[ -n "${FFMPEG_SRC}" ]]; then
    if [[ ! -x "${FFMPEG_SRC}/configure" ]]; then
      echo "error: --ffmpeg-src '${FFMPEG_SRC}' has no configure script" >&2
      exit 1
    fi
    return
  fi
  FFMPEG_SRC="${REPO_ROOT}/scratchpad/ffmpeg-${FFMPEG_VERSION}"
  if [[ ! -x "${FFMPEG_SRC}/configure" ]]; then
    local tarball="${REPO_ROOT}/scratchpad/ffmpeg-${FFMPEG_VERSION}.tar.xz"
    if [[ ! -f "${tarball}" ]]; then
      echo "Downloading FFmpeg ${FFMPEG_VERSION}..."
      curl -fSL "https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz" -o "${tarball}"
    fi
    tar -xf "${tarball}" -C "${REPO_ROOT}/scratchpad"
  fi
}

detect_ndk() {
  if [[ -n "${ANDROID_NDK_HOME:-}" && -d "${ANDROID_NDK_HOME}" ]]; then
    echo "${ANDROID_NDK_HOME}"
    return
  fi
  for base in "/opt/homebrew/share/android-commandlinetools/ndk" "${ANDROID_HOME:-}/ndk" "${HOME}/Library/Android/sdk/ndk"; do
    if [[ -d "${base}" ]]; then
      local latest
      latest="$(ls -1 "${base}" | sort -V | tail -n 1)"
      if [[ -n "${latest}" && -d "${base}/${latest}" ]]; then
        echo "${base}/${latest}"
        return
      fi
    fi
  done
  echo ""
}

COMMON_LGPL_FLAGS=(
  --disable-gpl
  --disable-nonfree
  --disable-programs
  --disable-doc
  --disable-debug
  --disable-shared
  --enable-static
  --enable-pic
  --enable-avdevice
  --disable-postproc
  --enable-avutil
  --enable-avcodec
  --enable-avformat
  --enable-swscale
  --enable-swresample
  --enable-avfilter
)

write_manifest() {
  local extra_flags="$1"
  python3 - "${OUT_PREFIX}" "${TARGET}" "${FFMPEG_VERSION}" "${extra_flags}" <<'PY'
import hashlib, json, os, sys
from pathlib import Path

prefix = Path(sys.argv[1])
target, ver, flags = sys.argv[2], sys.argv[3], sys.argv[4]
artifacts = {}
for p in sorted(prefix.rglob("*")):
    if p.is_file() and (p.suffix in {".a", ".so", ".dylib", ".wasm", ".mjs", ".lib", ".dll"}):
        h = hashlib.sha256(p.read_bytes()).hexdigest()
        artifacts[str(p.relative_to(prefix))] = {"sha256": h, "bytes": p.stat().st_size}

manifest = {
    "target": target,
    "ffmpeg_version": ver,
    "license": "LGPL-2.1-or-later",
    "gpl": False,
    "nonfree": False,
    "configure_extra": flags,
    "artifacts": artifacts,
}
(prefix / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
print(f"wrote {prefix / 'manifest.json'} ({len(artifacts)} artifacts)")
PY
}

build_macos_arm64() {
  local sdk
  sdk="$(xcrun --sdk macosx --show-sdk-path)"
  local extra=(
    --prefix="${OUT_PREFIX}"
    --arch=arm64
    --target-os=darwin
    --cc="clang"
    --extra-cflags="-arch arm64 -mmacosx-version-min=14.0 -isysroot ${sdk}"
    --extra-ldflags="-arch arm64 -mmacosx-version-min=14.0 -isysroot ${sdk}"
    --enable-videotoolbox
    --enable-audiotoolbox
    --enable-neon
  )
  (cd "${WORK_DIR}" && "${FFMPEG_SRC}/configure" "${COMMON_LGPL_FLAGS[@]}" "${extra[@]}" && make -j"${JOBS}" && make install)
  write_manifest "${extra[*]}"
}

build_ios() {
  local sdk_name="$1"
  local min_flag="$2"
  local sdk
  sdk="$(xcrun --sdk "${sdk_name}" --show-sdk-path)"
  local cc
  cc="$(xcrun --sdk "${sdk_name}" --find clang)"
  local extra=(
    --prefix="${OUT_PREFIX}"
    --enable-cross-compile
    --arch=arm64
    --target-os=darwin
    --cc="${cc}"
    --sysroot="${sdk}"
    --extra-cflags="-arch arm64 ${min_flag} -isysroot ${sdk}"
    --extra-ldflags="-arch arm64 ${min_flag} -isysroot ${sdk}"
    --enable-videotoolbox
    --enable-audiotoolbox
    --disable-outdev=audiotoolbox
    --enable-neon
    --disable-iconv
  )
  (cd "${WORK_DIR}" && "${FFMPEG_SRC}/configure" "${COMMON_LGPL_FLAGS[@]}" "${extra[@]}" && make -j"${JOBS}" && make install)
  write_manifest "${extra[*]}"
}

build_android() {
  local arch="$1"
  local triple="$2"
  local extra_arch_flags="$3"
  local api="${ANDROID_API:-24}"
  local ndk
  ndk="$(detect_ndk)"
  if [[ -z "${ndk}" ]]; then
    echo "error: Android NDK not found (set ANDROID_NDK_HOME)" >&2
    exit 1
  fi
  local host_tag="darwin-x86_64"
  if [[ "$(uname -s)" == "Linux" ]]; then host_tag="linux-x86_64"; fi
  local tc="${ndk}/toolchains/llvm/prebuilt/${host_tag}"
  local cc="${tc}/bin/${triple}${api}-clang"
  local extra=(
    --prefix="${OUT_PREFIX}"
    --enable-cross-compile
    --arch="${arch}"
    --target-os=android
    --cc="${cc}"
    --ar="${tc}/bin/llvm-ar"
    --ranlib="${tc}/bin/llvm-ranlib"
    --nm="${tc}/bin/llvm-nm"
    --strip="${tc}/bin/llvm-strip"
    --sysroot="${tc}/sysroot"
    --extra-cflags="-O2 ${extra_arch_flags}"
    --extra-ldflags="-Wl,-z,max-page-size=16384"
    --enable-jni
    --enable-mediacodec
  )
  (cd "${WORK_DIR}" && "${FFMPEG_SRC}/configure" "${COMMON_LGPL_FLAGS[@]}" "${extra[@]}" && make -j"${JOBS}" && make install)
  write_manifest "${extra[*]}"
}

build_wasm() {
  if ! command -v emcc >/dev/null 2>&1; then
    echo "error: emcc not found on PATH; install Emscripten SDK (emsdk) first" >&2
    exit 1
  fi
  local extra=(
    --prefix="${OUT_PREFIX}"
    --enable-cross-compile
    --arch=x86_32
    --target-os=none
    --cc=emcc
    --cxx=em++
    --ar=emar
    --ranlib=emranlib
    --nm=emnm
    --disable-x86asm
    --disable-inline-asm
    --disable-asm
    --disable-pthreads
    --disable-network
    --disable-sdl2
    --disable-stripping
    --extra-cflags="-O2 -sUSE_ZLIB=1"
  )
  (cd "${WORK_DIR}" && emconfigure "${FFMPEG_SRC}/configure" "${COMMON_LGPL_FLAGS[@]}" "${extra[@]}" && emmake make -j"${JOBS}" && emmake make install)

  local exported_functions
  exported_functions="$(python3 - "${REPO_ROOT}/wasm/bridge.mjs" <<'PY'
import json, re, sys
src = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r"export const WASM_C_EXPORTS = Object\.freeze\(\[([\s\S]*?)\]\);", src)
if not m:
    raise SystemExit("WASM_C_EXPORTS not found in wasm/bridge.mjs")
names = ["_" + x for x in re.findall(r'"(mbt_wasm_[a-zA-Z0-9_]+)"', m.group(1))]
print(json.dumps(names))
PY
)"
  echo "Linking wasm/mbt_ffmpeg_wasm.c -> ${OUT_PREFIX}/mbt_ffmpeg.mjs + mbt_ffmpeg.wasm..."
  emcc -O2 \
    -I"${OUT_PREFIX}/include" \
    "${REPO_ROOT}/wasm/mbt_ffmpeg_wasm.c" \
    "${OUT_PREFIX}/lib/libavdevice.a" \
    "${OUT_PREFIX}/lib/libavfilter.a" \
    "${OUT_PREFIX}/lib/libavformat.a" \
    "${OUT_PREFIX}/lib/libavcodec.a" \
    "${OUT_PREFIX}/lib/libswscale.a" \
    "${OUT_PREFIX}/lib/libswresample.a" \
    "${OUT_PREFIX}/lib/libavutil.a" \
    -sUSE_ZLIB=1 \
    -sMODULARIZE=1 \
    -sEXPORT_ES6=1 \
    -sALLOW_MEMORY_GROWTH=1 \
    -sENVIRONMENT=web,worker,node \
    -sEXPORTED_RUNTIME_METHODS='["UTF8ToString","stringToUTF8","HEAPU8"]' \
    -sEXPORTED_FUNCTIONS="${exported_functions}" \
    -o "${OUT_PREFIX}/mbt_ffmpeg.mjs"
  write_manifest "${extra[*]}"
}

# Pick zig cc or MinGW gcc for Windows GNU targets.
windows_toolchain() {
  local zig_target="$1"
  local mingw_cc="$2"
  local cc ar ranlib
  if command -v zig >/dev/null 2>&1; then
    local wrap="${WORK_DIR}/zig-cc.sh"
    cat > "${wrap}" <<EOF
#!/bin/sh
# Filter GNU-ld-only flags that zig cc's LLD driver rejects on mingw32 targets.
first=1
for a in "\$@"; do
  if [ "\$first" -eq 1 ]; then
    set --
    first=0
  fi
  case "\$a" in
    -Wl,--pic-executable*|--pic-executable|-Wl,--image-base,*) continue ;;
  esac
  set -- "\$@" "\$a"
done
exec zig cc -target ${zig_target} "\$@"
EOF
    chmod +x "${wrap}"
    local ar_wrap="${WORK_DIR}/zig-ar.sh"
    cat > "${ar_wrap}" <<'EOF'
#!/bin/sh
exec zig ar "$@"
EOF
    chmod +x "${ar_wrap}"
    local ranlib_wrap="${WORK_DIR}/zig-ranlib.sh"
    cat > "${ranlib_wrap}" <<'EOF'
#!/bin/sh
exec zig ranlib "$@"
EOF
    chmod +x "${ranlib_wrap}"
    cc="${wrap}"
    ar="${ar_wrap}"
    ranlib="${ranlib_wrap}"
  elif command -v "${mingw_cc}" >/dev/null 2>&1; then
    cc="${mingw_cc}"
    local prefix="${mingw_cc%-gcc}"
    ar="${prefix}-ar"
    ranlib="${prefix}-ranlib"
    command -v "${ar}" >/dev/null 2>&1 || ar="ar"
    command -v "${ranlib}" >/dev/null 2>&1 || ranlib="ranlib"
  else
    echo "error: Windows cross-compiler not found (install zig, or ${mingw_cc})" >&2
    exit 1
  fi
  printf '%s\n%s\n%s\n' "${cc}" "${ar}" "${ranlib}"
}

build_windows() {
  local arch="$1"
  local zig_target="$2"
  local mingw_cc="$3"
  local extra_cflags="$4"
  local cc ar ranlib
  local tc
  tc="$(windows_toolchain "${zig_target}" "${mingw_cc}")"
  cc="$(printf '%s\n' "${tc}" | sed -n '1p')"
  ar="$(printf '%s\n' "${tc}" | sed -n '2p')"
  ranlib="$(printf '%s\n' "${tc}" | sed -n '3p')"
  local extra=(
    --prefix="${OUT_PREFIX}"
    --enable-cross-compile
    --arch="${arch}"
    --target-os=mingw32
    --cc="${cc}"
    --ar="${ar}"
    --ranlib="${ranlib}"
    --disable-x86asm
    --disable-inline-asm
    --disable-asm
    --disable-iconv
    --disable-pthreads
    --disable-schannel
    --disable-mediafoundation
    --disable-d3d11va
    --disable-d3d12va
    --disable-dxva2
    --extra-cflags="-O2 ${extra_cflags}"
    --extra-libs="-lws2_32 -lbcrypt -lsecur32 -lole32 -luuid -luser32 -ladvapi32 -lshell32 -lgdi32"
  )
  (cd "${WORK_DIR}" && "${FFMPEG_SRC}/configure" "${COMMON_LGPL_FLAGS[@]}" "${extra[@]}" && make -j"${JOBS}" && make install)
  write_manifest "${extra[*]}"
}

ensure_ffmpeg_src
case "${TARGET}" in
  macos-arm64) build_macos_arm64 ;;
  ios-arm64) build_ios iphoneos "-miphoneos-version-min=17.0" ;;
  ios-sim-arm64) build_ios iphonesimulator "-mios-simulator-version-min=17.0" ;;
  android-arm64) build_android aarch64 aarch64-linux-android "" ;;
  android-armv7) build_android arm armv7a-linux-androideabi "-march=armv7-a -mfloat-abi=softfp -mfpu=neon" ;;
  android-x86_64) build_android x86_64 x86_64-linux-android "" ;;
  windows-x86_64) build_windows x86_64 x86_64-windows-gnu x86_64-w64-mingw32-gcc "" ;;
  windows-arm64) build_windows aarch64 aarch64-windows-gnu aarch64-w64-mingw32-gcc "-DWINAPI_FAMILY=WINAPI_FAMILY_DESKTOP_APP" ;;
  wasm) build_wasm ;;
  *) echo "unsupported target: ${TARGET}" >&2; usage; exit 1 ;;
esac
