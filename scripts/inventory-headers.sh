#!/usr/bin/env bash
# Seed inventory for manifest-based generation: list candidate function
# declarations per public libav* header.
#
#   scripts/inventory-headers.sh <include-root> [lib ...]
#
# Output (stdout): one `LIB HEADER FUNC` line per plausible declaration.
# This is a triage aid for FfmpegTools manifests (docs/PORTING.md), NOT a
# binder: static-inline, macro, typedef, and variadic entries are filtered
# or flagged downstream. Headers whose functions cannot be linked
# directly (static inline) are exactly what the glue-shim triage needs.
set -euo pipefail

INC="${1:?usage: inventory-headers.sh <include-root> [libavutil|libavcodec|...]}"
shift || true
LIBS=("$@")
if [[ ${#LIBS[@]} -eq 0 ]]; then
  LIBS=(libavutil libavcodec libavformat libavfilter libswscale libswresample libavdevice)
fi

for lib in "${LIBS[@]}"; do
  dir="${INC}/${lib}"
  [[ -d "${dir}" ]] || continue
  for h in "${dir}"/*.h; do
    [[ -f "${h}" ]] || continue
    # Function-shaped declarations: name at column-ish start, '(' params, ';'
    # end. Skip typedefs, macros, and struct fields heuristically; the
    # manifest author confirms against the header before emitting.
    rg -No --no-filename \
      -r '$1' \
      '^[a-zA-Z_][a-zA-Z0-9_ \*]*?\b(av_[a-z0-9_]+|ff_[a-z0-9_]+)\s*\(' \
      "${h}" 2>/dev/null \
      | sort -u \
      | sed "s/^/${lib} $(basename "${h}") /" || true
  done
done
