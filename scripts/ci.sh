#!/usr/bin/env bash
# Full CI gate for mbt-ffmpeg. Run ONCE at the end of a change (never per
# file save): whole-module check + tests + tree invariants + probe smoke.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

./scripts/check-tree.sh
./scripts/ffmpeg-build.sh check
./scripts/ffmpeg-build.sh test
./scripts/ffmpeg-build.sh probe
echo "ci: ok"
