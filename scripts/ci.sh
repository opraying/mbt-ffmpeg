#!/usr/bin/env bash
# Full CI gate for mbt-ffmpeg (native + js). Run ONCE at the end of a change:
# tree invariants + native check/test (all 7 libav* packages + FfmpegRuntime)
# + pipeline + js check/test + Wasm C-ABI compile + bridge drift.
set -euo pipefail

if [ "$(uname -s)" = "Darwin" ] && [ -d /opt/homebrew/lib/pkgconfig ]; then
  export PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
fi
cd "$(dirname "${BASH_SOURCE[0]}")/.."

./scripts/check-tree.sh
python3 scripts/gen-ffi.py --check --verify-headers
python3 scripts/check-abi.py
./scripts/ffmpeg-build.sh check
./scripts/ffmpeg-build.sh test
./scripts/ffmpeg-build.sh probe
./scripts/ffmpeg-build.sh check-js
./scripts/ffmpeg-build.sh test-js

echo "ci: examples/pipeline"
moon test --target native -p opraying/ffmpeg/examples/pipeline
moon test --target js -p opraying/ffmpeg/examples/pipeline
moon run examples/pipeline --target native
moon run examples/pipeline --target js

echo "ci: wasm C-ABI + bridge"
mkdir -p scratchpad
cc -Wall -Wextra -Werror -c wasm/mbt_ffmpeg_wasm.c \
  $(pkg-config --cflags libavdevice libavfilter libavformat libavcodec libavutil libswscale libswresample) \
  -o scratchpad/mbt_ffmpeg_wasm.o
node wasm/test-bridge.mjs
node wasm/test-worker.mjs

echo "ci: AddressSanitizer C-ABI + pipeline"
./scripts/check-asan.sh

echo "ci: ok"
