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
# Build profiles (every target: wasm and native static slices such as
# macos-arm64, ios-arm64, ios-sim-arm64, android-*, windows-*; default "full"
# keeps existing builds unchanged):
#   FFMPEG_PROFILE=full        existing full component set (-O2 where the target sets it)
#   FFMPEG_PROFILE=full-small  -Oz, --enable-small (all components, smaller code)
#   FFMPEG_PROFILE=web-core    -Oz, --enable-small --disable-everything + common web
#                              video/audio codecs, containers, parsers, bsfs, filters
#   FFMPEG_PROFILE=audio-only  -Oz, --enable-small --disable-everything + audio only
#   FFMPEG_PROFILE=minimal     -Oz, --enable-small --disable-everything + mpeg4/pcm_s16le
#   FFMPEG_CONFIGURE_EXTRA     extra configure flags appended last for any target/profile,
#                              e.g. FFMPEG_CONFIGURE_EXTRA="--enable-decoder=vp8 --enable-filter=negate"
#   Trimmed profiles keep --disable-devices + --enable-avdevice so libavdevice and
#   all Wasm C-ABI exports stay intact.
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
FFMPEG_PROFILE="${FFMPEG_PROFILE:-full}"
FFMPEG_WASM_SIMD="${FFMPEG_WASM_SIMD:-0}"
FFMPEG_WASM_THREADS="${FFMPEG_WASM_THREADS:-0}"
FFMPEG_WASM_PTHREAD_POOL="${FFMPEG_WASM_PTHREAD_POOL:-4}"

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

# Resolve FFMPEG_PROFILE once: PROFILE_FLAGS (configure) and PROFILE_OPT (cflags).
PROFILE_FLAGS=()
PROFILE_OPT=""
EXTRA_FLAGS=()
load_profile() {
  local flag
  while IFS= read -r flag; do
    [[ -n "$flag" ]] && PROFILE_FLAGS+=("$flag")
  done < <(profile_configure_flags)
  if [[ "$FFMPEG_PROFILE" != "full" ]]; then
    PROFILE_OPT="-Oz"
    echo "FFmpeg profile: $FFMPEG_PROFILE for $TARGET ($PROFILE_OPT)"
  fi
}

# EXTRA_FLAGS = target flags + profile flags + FFMPEG_CONFIGURE_EXTRA (last wins).
with_profile() {
  EXTRA_FLAGS=("$@")
  local flag
  for flag in ${PROFILE_FLAGS[@]+"${PROFILE_FLAGS[@]}"}; do
    EXTRA_FLAGS+=("$flag")
  done
  if [[ -n "${FFMPEG_CONFIGURE_EXTRA:-}" ]]; then
    # shellcheck disable=SC2206
    EXTRA_FLAGS+=(${FFMPEG_CONFIGURE_EXTRA})
  fi
}

build_macos_arm64() {
  local sdk
  sdk="$(xcrun --sdk macosx --show-sdk-path)"
  local extra=(
    --prefix="${OUT_PREFIX}"
    --arch=arm64
    --target-os=darwin
    --cc="clang"
    --extra-cflags="-arch arm64 -mmacosx-version-min=14.0 -isysroot ${sdk} ${PROFILE_OPT}"
    --extra-ldflags="-arch arm64 -mmacosx-version-min=14.0 -isysroot ${sdk}"
    --enable-videotoolbox
    --enable-audiotoolbox
    --enable-neon
  )
  with_profile "${extra[@]}"
  (cd "${WORK_DIR}" && "${FFMPEG_SRC}/configure" "${COMMON_LGPL_FLAGS[@]}" "${EXTRA_FLAGS[@]}" && make -j"${JOBS}" && make install)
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
    --extra-cflags="-arch arm64 ${min_flag} -isysroot ${sdk} ${PROFILE_OPT}"
    --extra-ldflags="-arch arm64 ${min_flag} -isysroot ${sdk}"
    --enable-videotoolbox
    --enable-audiotoolbox
    --disable-outdev=audiotoolbox
    --enable-neon
    --disable-iconv
  )
  with_profile "${extra[@]}"
  (cd "${WORK_DIR}" && "${FFMPEG_SRC}/configure" "${COMMON_LGPL_FLAGS[@]}" "${EXTRA_FLAGS[@]}" && make -j"${JOBS}" && make install)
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
    --extra-cflags="-O2 ${extra_arch_flags} ${PROFILE_OPT}"
    --extra-ldflags="-Wl,-z,max-page-size=16384"
    --enable-jni
    --enable-mediacodec
  )
  with_profile "${extra[@]}"
  (cd "${WORK_DIR}" && "${FFMPEG_SRC}/configure" "${COMMON_LGPL_FLAGS[@]}" "${EXTRA_FLAGS[@]}" && make -j"${JOBS}" && make install)
  write_manifest "${extra[*]}"
}

profile_configure_flags() {
  case "${FFMPEG_PROFILE}" in
    full) ;;
    full-small)
      printf '%s\n' --enable-small
      ;;
    web-core)
      printf '%s\n' --enable-small --disable-everything --disable-devices \
        --enable-decoder=h264,hevc,vp8,vp9,mpeg4,mjpeg,png,aac,mp3,opus,vorbis,flac,pcm_s16le,pcm_f32le,pcm_s16be,pcm_u8 \
        --enable-encoder=mpeg4,mjpeg,png,aac,opus,flac,pcm_s16le,pcm_f32le \
        --enable-demuxer=mov,matroska,mpegts,mp3,ogg,wav,flac,image2,rawvideo \
        --enable-muxer=mp4,matroska,webm,mpegts,ogg,wav,flac,rawvideo \
        --enable-parser=h264,hevc,vp8,vp9,aac,mpegaudio,opus,mpeg4video \
        --enable-bsf=h264_mp4toannexb,hevc_mp4toannexb,aac_adtstoasc,null \
        --enable-filter=buffer,buffersink,abuffer,abuffersink,scale,crop,hflip,vflip,transpose,format,aformat,aresample,volume,fps,null,anull,asetnsamples \
        --enable-protocol=file,pipe
      ;;
    audio-only)
      printf '%s\n' --enable-small --disable-everything --disable-devices \
        --enable-decoder=aac,mp3,opus,vorbis,flac,pcm_s16le,pcm_f32le \
        --enable-encoder=aac,opus,flac,pcm_s16le,pcm_f32le \
        --enable-demuxer=wav,ogg,flac,mp3,matroska,mov \
        --enable-muxer=wav,ogg,flac,mp3,matroska,mp4 \
        --enable-parser=aac,mpegaudio,opus,vorbis,flac \
        --enable-filter=abuffer,abuffersink,aformat,aresample,volume,anull,asetnsamples \
        --enable-protocol=file,pipe
      ;;
    minimal)
      printf '%s\n' --enable-small --disable-everything --disable-devices \
        --enable-decoder=mpeg4,pcm_s16le \
        --enable-encoder=mpeg4,pcm_s16le \
        --enable-demuxer=mpegts,wav \
        --enable-muxer=mpegts,wav \
        --enable-parser=mpeg4video \
        --enable-filter=buffer,buffersink,abuffer,abuffersink,hflip,format,aformat,aresample \
        --enable-protocol=file,pipe
      ;;
    *)
      echo "error: unknown FFMPEG_PROFILE '${FFMPEG_PROFILE}' (expected full|full-small|web-core|audio-only|minimal)" >&2
      exit 1
      ;;
  esac
}

build_wasm() {
  if ! command -v emcc >/dev/null 2>&1; then
    echo "error: emcc not found on PATH; install Emscripten SDK (emsdk) first" >&2
    exit 1
  fi
  local wasm_opt="-O2"
  if [[ -n "${PROFILE_OPT}" ]]; then
    wasm_opt="${PROFILE_OPT}"
  fi
  local wasm_cflags="${wasm_opt} -sUSE_ZLIB=1"
  local wasm_ldflags=""
  local wasm_link_extra=()
  local pthread_flag="--disable-pthreads"
  if [[ "${FFMPEG_WASM_SIMD}" == "1" ]]; then
    wasm_cflags="${wasm_cflags} -msimd128"
    wasm_link_extra+=(-msimd128)
  fi
  if [[ "${FFMPEG_WASM_THREADS}" == "1" ]]; then
    pthread_flag="--enable-pthreads"
    wasm_cflags="${wasm_cflags} -pthread"
    wasm_ldflags="${wasm_ldflags} -pthread"
    wasm_link_extra+=(-pthread "-sPTHREAD_POOL_SIZE=${FFMPEG_WASM_PTHREAD_POOL}")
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
    "${pthread_flag}"
    --disable-network
    --disable-sdl2
    --disable-stripping
    --extra-cflags="${wasm_cflags}"
  )
  if [[ -n "${wasm_ldflags}" ]]; then
    extra+=(--extra-ldflags="${wasm_ldflags}")
  fi
  with_profile "${extra[@]}"
  (cd "${WORK_DIR}" && emconfigure "${FFMPEG_SRC}/configure" "${COMMON_LGPL_FLAGS[@]}" "${EXTRA_FLAGS[@]}" && emmake make -j"${JOBS}" && emmake make install)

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
  emcc "${wasm_opt}" "${wasm_link_extra[@]}" \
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
    --extra-cflags="-O2 ${extra_cflags} ${PROFILE_OPT}"
    --extra-libs="-lws2_32 -lbcrypt -lsecur32 -lole32 -luuid -luser32 -ladvapi32 -lshell32 -lgdi32"
  )
  with_profile "${extra[@]}"
  (cd "${WORK_DIR}" && "${FFMPEG_SRC}/configure" "${COMMON_LGPL_FLAGS[@]}" "${EXTRA_FLAGS[@]}" && make -j"${JOBS}" && make install)
  write_manifest "${extra[*]}"
}

ensure_ffmpeg_src
load_profile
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
