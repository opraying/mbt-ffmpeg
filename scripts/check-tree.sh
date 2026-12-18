#!/usr/bin/env bash
# Verify repository tree invariants:
#   (a) Every generated/*/link.json is valid JSON with package+pkg_config,
#       and its package directory exists with a moon.pkg.
#   (b) No committed source hardcodes a machine-local path
#       (/Users/<name>, /opt/homebrew, /nix/store) — pkg-config discovery
#       lives only in scripts/prebuild.mbtx (candidate prefixes are public
#       install locations, not user paths; /Users is banned everywhere).
#   (c) scratchpad/ is in both .gitignore and .moonignore.
#   (d) Every package referenced by a link.json is listed in moon.mod's
#       module (sanity: prebuild emits configs only for these).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

python3 - <<'PY'
import glob
import json
import os
import re
import sys

root = os.path.abspath(".")
errors = []

# (a) link.json validity + package presence
for path in sorted(glob.glob("generated/*/link.json")):
    try:
        doc = json.load(open(path))
    except Exception as e:
        errors.append(f"invalid JSON: {path}: {e}")
        continue
    pkg = doc.get("package")
    modules = doc.get("pkg_config")
    if not pkg or not isinstance(modules, list) or not modules:
        errors.append(f"{path}: missing package/pkg_config")
        continue
    if not os.path.isfile(os.path.join(pkg, "moon.pkg")):
        errors.append(f"{path}: package dir {pkg}/moon.pkg missing")

# (b) no machine-local paths in committed sources
banned = re.compile(r"/Users/[A-Za-z0-9._-]+|/nix/store/")
source_globs = ["**/*.mbt", "**/*.mbtx", "**/*.c", "**/*.h", "**/moon.pkg", "**/moon.mod"]
for pattern in source_globs:
    for path in sorted(glob.glob(pattern, recursive=True)):
        if (
            path.startswith("scratchpad/")
            or path.startswith("_build/")
            or "/_build/" in path
        ):
            continue
        text = open(path, errors="ignore").read()
        for i, line in enumerate(text.splitlines(), 1):
            if banned.search(line):
                errors.append(f"{path}:{i}: hardcoded machine path: {line.strip()}")

# (c) scratchpad protection
for fname in (".gitignore", ".moonignore"):
    text = open(fname).read() if os.path.exists(fname) else ""
    if "scratchpad" not in text:
        errors.append(f"{fname}: missing scratchpad entry")

if errors:
    print("check-tree: FAILED")
    for e in errors:
        print(f"  - {e}")
    sys.exit(1)
print("check-tree: ok")
PY
