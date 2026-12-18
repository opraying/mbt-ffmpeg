#!/usr/bin/env bash
# Full CI gate for mbt-ffmpeg (native + js). Run ONCE at the end of a change:
# tree invariants + native check/test/probe + js check/test.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

./scripts/check-tree.sh
./scripts/ffmpeg-build.sh check
./scripts/ffmpeg-build.sh test
./scripts/ffmpeg-build.sh probe
./scripts/ffmpeg-build.sh check-js
./scripts/ffmpeg-build.sh test-js
echo "ci: ok"
