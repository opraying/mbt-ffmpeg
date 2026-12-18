#!/usr/bin/env python3
"""
objc2/jni-style ABI & Public API Surface Checker for opraying/ffmpeg.

Checks:
  1. Native C FFI parity: every MoonBit extern "C" fn across all packages
     matches its C definition in Av*/glue.c, Sw*/glue.c, or FfmpegRuntime/*.c
     in symbol presence, exact parameter count, and FFI type compatibility.
     Also reports unused/orphaned non-static C bridge symbols.
  2. Wasm C-ABI & JS Bridge parity: exact 1-to-1 symbol parity between
     EMSCRIPTEN_KEEPALIVE exports in wasm/mbt_ffmpeg_wasm.c and WASM_C_EXPORTS
     in wasm/bridge.mjs, plus exact arity match for every mbt_wasm_* call site
     in *_js.mbt.
  3. Strict C prototype/header compile check against installed FFmpeg headers
     (cc -fsyntax-only -Wall -Wextra -Werror=incompatible-pointer-types
      -Werror=implicit-function-declaration -Werror=int-conversion).
  4. Deterministic snapshot manifest (abi-manifest.json): verifies Native C
     signatures, Wasm C-ABI signatures, and public MoonBit APIs from every
     */pkg.generated.mbti have not drifted unintentionally.

Usage:
  python3 scripts/check-abi.py           # verify all checks + manifest
  python3 scripts/check-abi.py --update  # verify all checks + regenerate abi-manifest.json
"""

from __future__ import annotations

import argparse
import difflib
import glob
import json
import os
import platform
import re
import shlex
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST_PATH = ROOT / "abi-manifest.json"

PACKAGES = [
    "FfmpegRuntime",
    "AvUtil",
    "AvCodec",
    "AvFormat",
    "SwScale",
    "SwResample",
    "AvFilter",
    "AvDevice",
]

# Direct upstream libav* symbols declared in MoonBit (not defined in glue.c).
DIRECT_FFMPEG_C_SYMBOLS = {
    "avutil_version": ("unsigned", []),
    "avcodec_version": ("unsigned", []),
    "avformat_version": ("unsigned", []),
    "swscale_version": ("unsigned", []),
    "swresample_version": ("unsigned", []),
    "avfilter_version": ("unsigned", []),
    "avdevice_version": ("unsigned", []),
}


def strip_c_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    text = re.sub(r"//[^\n]*", "", text)
    return text


def normalize_ws(s: str) -> str:
    return " ".join(s.split())


def split_c_params(params_str: str) -> list[str]:
    s = normalize_ws(params_str)
    if not s or s == "void":
        return []
    parts: list[str] = []
    depth = 0
    cur: list[str] = []
    for ch in s:
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append("".join(cur).strip())
            cur = []
        else:
            cur.append(ch)
    if cur:
        parts.append("".join(cur).strip())
    return [p for p in parts if p]


def c_param_type(param: str) -> str:
    """Extract normalized C type from a parameter declaration like const char *name."""
    p = normalize_ws(param)
    p = re.sub(r"\[[^\]]*\]$", " *", p).strip()
    if "(*" in p:
        return "void *"
    m = re.match(r"^(.*?\*)\s*[A-Za-z_][A-Za-z0-9_]*$", p)
    if m:
        return normalize_ws(m.group(1))
    type_keywords = {
        "void", "int", "char", "short", "long", "unsigned", "signed",
        "float", "double", "bool", "_Bool", "size_t", "ssize_t",
        "int8_t", "uint8_t", "int16_t", "uint16_t", "int32_t", "uint32_t",
        "int64_t", "uint64_t", "moonbit_bytes_t", "moonbit_value_t",
    }
    tokens = p.split()
    if len(tokens) >= 2 and tokens[-1] not in type_keywords and not tokens[-1].endswith("*"):
        return " ".join(tokens[:-1])
    return p


def c_type_kind(ctype: str) -> str:
    t = normalize_ws(ctype).replace("const ", "").strip()
    if t == "void":
        return "void"
    if "*" in t or t in ("moonbit_bytes_t", "moonbit_value_t"):
        return "ptr"
    if t in ("int32_t", "int", "signed", "signed int", "bool", "_Bool"):
        return "i32"
    if t in ("uint32_t", "unsigned", "unsigned int"):
        return "u32"
    if t in ("int64_t", "long long", "intptr_t", "ssize_t"):
        return "i64"
    if t in ("uint64_t", "unsigned long long", "uintptr_t", "size_t"):
        return "u64"
    if t == "double":
        return "f64"
    if t == "float":
        return "f32"
    if t in ("int16_t", "short"):
        return "i16"
    if t in ("uint16_t", "unsigned short"):
        return "u16"
    if t in ("int8_t", "char", "signed char"):
        return "i8"
    if t in ("uint8_t", "unsigned char"):
        return "u8"
    if t.startswith("enum "):
        return "i32"
    return f"other:{t}"


def mbt_type_kind(mtype: str) -> str:
    t = normalize_ws(mtype)
    if "." in t and not t.startswith("FixedArray"):
        t = t.split(".")[-1]
    if t == "Unit":
        return "void"
    if t in ("Int", "Int32", "Bool"):
        return "i32"
    if t in ("UInt", "UInt32"):
        return "u32"
    if t == "Int64":
        return "i64"
    if t == "UInt64":
        return "u64"
    if t == "Double":
        return "f64"
    if t == "Float":
        return "f32"
    if t == "Byte":
        return "u8"
    if t == "Bytes" or t.startswith("FixedArray[") or t.startswith("FuncRef[") or t == "String":
        return "ptr"
    if re.match(r"^[A-Z][A-Za-z0-9_]*$", t):
        return "ptr"
    return f"other:{t}"


def types_compatible(mbt_kind: str, c_kind: str) -> bool:
    if mbt_kind == c_kind:
        return True
    if {mbt_kind, c_kind} == {"i32", "u32"}:
        return True
    return False


def split_mbt_params(params_str: str) -> list[tuple[str, str]]:
    s = normalize_ws(params_str)
    if not s:
        return []
    parts: list[str] = []
    depth = 0
    cur: list[str] = []
    for ch in s:
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append("".join(cur).strip())
            cur = []
        else:
            cur.append(ch)
    if cur:
        parts.append("".join(cur).strip())
    result: list[tuple[str, str]] = []
    for p in parts:
        if not p:
            continue
        if ":" in p:
            name, ty = p.split(":", 1)
            result.append((name.strip(), ty.strip()))
        else:
            result.append(("_", p.strip()))
    return result


def parse_c_functions(files: list[Path], only_keepalive: bool = False) -> dict[str, dict]:
    defs: dict[str, dict] = {}
    if only_keepalive:
        pattern = re.compile(
            r"EMSCRIPTEN_KEEPALIVE\s+([A-Za-z_][A-Za-z0-9_\s\*]*?)\b([A-Za-z_][A-Za-z0-9_]*)\s*\(([^;{}]*)\)\s*\{",
            re.S,
        )
    else:
        pattern = re.compile(
            r"(?m)^([A-Za-z_][A-Za-z0-9_\s\*]*?)\b([A-Za-z_][A-Za-z0-9_]*)\s*\(([^;{}]*)\)\s*\{",
        )
    for path in files:
        txt = strip_c_comments(path.read_text(encoding="utf-8"))
        rel = str(path.relative_to(ROOT))
        for m in pattern.finditer(txt):
            ret = normalize_ws(m.group(1))
            name = m.group(2)
            params_raw = normalize_ws(m.group(3))
            if not only_keepalive:
                if ret.startswith("static ") or " static " in f" {ret} ":
                    continue
                if name in ("if", "for", "while", "switch", "else"):
                    continue
            params = split_c_params(params_raw)
            param_types = [c_param_type(p) for p in params]
            sig = f"{ret} {name}({params_raw or 'void'})"
            defs[name] = {
                "file": rel,
                "ret": ret,
                "params": params,
                "param_types": param_types,
                "params_count": len(params),
                "signature": sig,
            }
    return defs


def parse_native_extern_c() -> list[dict]:
    decls: list[dict] = []
    ext_c_re = re.compile(
        r'extern\s+"C"\s+fn\s+([A-Za-z0-9_]+)\s*\((.*?)\)\s*(?:->\s*([^\n=]+?))?\s*=\s*"([^"]+)"',
        re.S,
    )
    for pkg in PACKAGES:
        for path in sorted((ROOT / pkg).glob("*.mbt")):
            txt = path.read_text(encoding="utf-8")
            rel = str(path.relative_to(ROOT))
            for m in ext_c_re.finditer(txt):
                fn_name = m.group(1)
                params = split_mbt_params(m.group(2))
                ret = normalize_ws(m.group(3) or "Unit")
                c_sym = m.group(4)
                decls.append({
                    "file": rel,
                    "fn_name": fn_name,
                    "c_sym": c_sym,
                    "params": params,
                    "ret": ret,
                })
    return decls


def parse_cross_c_externs(c_files: list[Path]) -> set[str]:
    refs: set[str] = set()
    ext_re = re.compile(r"(?m)^extern\s+[^;]+\b(mbt_[A-Za-z0-9_]+)\s*\(")
    for path in c_files:
        txt = strip_c_comments(path.read_text(encoding="utf-8"))
        for m in ext_re.finditer(txt):
            refs.add(m.group(1))
    return refs


def parse_bridge_exports() -> list[str]:
    txt = (ROOT / "wasm" / "exports.generated.mjs").read_text(encoding="utf-8")
    m = re.search(r"export\s+const\s+WASM_C_EXPORTS\s*=\s*Object\.freeze\(\[(.*?)\]\)", txt, re.S)
    if not m:
        raise RuntimeError("Could not find WASM_C_EXPORTS in wasm/exports.generated.mjs")
    return re.findall(r'"(mbt_wasm_[A-Za-z0-9_]+)"', m.group(1))


def parse_js_wasm_calls() -> tuple[set[str], list[dict]]:
    all_refs: set[str] = set()
    call_sites: list[dict] = []
    numbered_re = re.compile(
        r'\b([A-Za-z0-9_]*call(?:_string)?(\d+)(?:_opt(?:_def)?)?)\s*\(\s*"(mbt_wasm_[A-Za-z0-9_]+)"'
    )
    wrapper_arity = {
        "wasm_sync": 2,
        "wasm_close_slot": 1,
        "wasm_get_i32": 1,
    }
    wrapper_re = re.compile(
        r'\b(wasm_sync|wasm_close_slot|wasm_get_i32)\s*\([^"\n]*?"(mbt_wasm_[A-Za-z0-9_]+)"'
    )
    any_sym_re = re.compile(r'"(mbt_wasm_[A-Za-z0-9_]+)"')

    for pkg in PACKAGES:
        for path in sorted((ROOT / pkg).glob("*_js.mbt")):
            txt = path.read_text(encoding="utf-8")
            rel = str(path.relative_to(ROOT))
            for m in any_sym_re.finditer(txt):
                all_refs.add(m.group(1))
            for m in numbered_re.finditer(txt):
                call_sites.append({
                    "file": rel,
                    "helper": m.group(1),
                    "arity": int(m.group(2)),
                    "sym": m.group(3),
                })
            for m in wrapper_re.finditer(txt):
                call_sites.append({
                    "file": rel,
                    "helper": m.group(1),
                    "arity": wrapper_arity[m.group(1)],
                    "sym": m.group(2),
                })
    return all_refs, call_sites


def parse_public_mbti() -> dict[str, list[str]]:
    api: dict[str, list[str]] = {}
    for pkg in PACKAGES:
        mbti = ROOT / pkg / "pkg.generated.mbti"
        if not mbti.exists():
            continue
        entries: list[str] = []
        for raw_line in mbti.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("//") or line.startswith("package ") or line.startswith("import"):
                continue
            if line in ("(", ")", "{", "}"):
                continue
            if line.startswith("pub "):
                entries.append(line)
        api[pkg] = sorted(entries)
    return api


def run_strict_c_compile_check(c_files: list[Path], wasm_c: Path) -> list[str]:
    errors: list[str] = []
    env = os.environ.copy()
    if platform.system() == "Darwin" and Path("/opt/homebrew/lib/pkgconfig").is_dir():
        cur = env.get("PKG_CONFIG_PATH", "")
        env["PKG_CONFIG_PATH"] = f"/opt/homebrew/lib/pkgconfig:{cur}" if cur else "/opt/homebrew/lib/pkgconfig"

    pkg_cfg = subprocess.run(
        [
            "pkg-config",
            "--cflags",
            "libavdevice",
            "libavfilter",
            "libavformat",
            "libavcodec",
            "libavutil",
            "libswscale",
            "libswresample",
        ],
        capture_output=True,
        text=True,
        env=env,
    )
    if pkg_cfg.returncode != 0:
        errors.append(f"pkg-config --cflags failed: {pkg_cfg.stderr.strip()}")
        return errors
    ff_cflags = shlex.split(pkg_cfg.stdout)

    moon_inc = Path.home() / ".moon" / "include"
    if not (moon_inc / "moonbit.h").exists():
        errors.append(f"moonbit.h not found at {moon_inc / 'moonbit.h'}")
        return errors

    strict_flags = [
        "-fsyntax-only",
        "-Wall",
        "-Wextra",
        "-Werror=incompatible-pointer-types",
        "-Werror=implicit-function-declaration",
        "-Werror=int-conversion",
    ]

    for c_file in [*[p for p in c_files if not p.name.endswith(".generated.c")], wasm_c]:
        cmd = ["cc", *strict_flags, f"-I{moon_inc}", *ff_cflags, str(c_file)]
        proc = subprocess.run(cmd, capture_output=True, text=True, env=env)
        if proc.returncode != 0:
            rel = c_file.relative_to(ROOT)
            errors.append(f"Strict C check failed for {rel}:\n{proc.stderr.strip()}")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description="Check Native/Wasm C ABI & MoonBit API surface.")
    parser.add_argument("--update", action="store_true", help="Regenerate abi-manifest.json after checks pass.")
    parser.add_argument("--skip-compile", action="store_true", help="Skip cc -fsyntax-only header check.")
    args = parser.parse_args()

    errors: list[str] = []

    # 1. Native C FFI check
    c_files = sorted(
        [Path(p) for p in glob.glob(str(ROOT / "Av*" / "*.c"))]
        + [Path(p) for p in glob.glob(str(ROOT / "Sw*" / "*.c"))]
        + [Path(p) for p in glob.glob(str(ROOT / "FfmpegRuntime" / "*.c"))]
    )
    c_defs = parse_c_functions(c_files, only_keepalive=False)
    native_decls = parse_native_extern_c()
    cross_c_refs = parse_cross_c_externs(c_files)

    referenced_c_syms: set[str] = set()
    for d in native_decls:
        sym = d["c_sym"]
        referenced_c_syms.add(sym)
        if sym in DIRECT_FFMPEG_C_SYMBOLS:
            c_ret, c_ptypes = DIRECT_FFMPEG_C_SYMBOLS[sym]
            if len(d["params"]) != len(c_ptypes):
                errors.append(f"Native FFI arity mismatch: {d['file']} {d['fn_name']} -> {sym}")
            if not types_compatible(mbt_type_kind(d["ret"]), c_type_kind(c_ret)):
                errors.append(f"Native FFI return mismatch: {d['file']} {d['fn_name']} -> {sym}")
            continue
        if sym not in c_defs:
            errors.append(f"Missing C definition for {d['file']} extern \"C\" fn {d['fn_name']} = \"{sym}\"")
            continue
        cdef = c_defs[sym]
        if len(d["params"]) != cdef["params_count"]:
            errors.append(
                f"Native FFI arity mismatch for {sym} ({d['file']} vs {cdef['file']}): "
                f"MoonBit has {len(d['params'])} params, C has {cdef['params_count']} ({cdef['signature']})"
            )
            continue
        mk_ret = mbt_type_kind(d["ret"])
        ck_ret = c_type_kind(cdef["ret"])
        if not types_compatible(mk_ret, ck_ret):
            errors.append(
                f"Native FFI return type mismatch for {sym} ({d['file']} vs {cdef['file']}): "
                f"MoonBit {d['ret']} ({mk_ret}) vs C {cdef['ret']} ({ck_ret})"
            )
        for idx, ((pname, mty), cty) in enumerate(zip(d["params"], cdef["param_types"])) :
            mk = mbt_type_kind(mty)
            ck = c_type_kind(cty)
            if not types_compatible(mk, ck):
                errors.append(
                    f"Native FFI param #{idx} ({pname}) mismatch for {sym} ({d['file']} vs {cdef['file']}): "
                    f"MoonBit {mty} ({mk}) vs C {cty} ({ck})"
                )

    unused_c_syms = sorted(
        sym for sym in c_defs if sym not in referenced_c_syms and sym not in cross_c_refs
    )

    # 2. Wasm C-ABI & JS Bridge check
    wasm_c = ROOT / "wasm" / "mbt_ffmpeg_wasm.c"
    wasm_c_files = [wasm_c]
    wasm_gen_c = ROOT / "wasm" / "mbt_ffmpeg_wasm.generated.c"
    if wasm_gen_c.exists():
        wasm_c_files.append(wasm_gen_c)
    wasm_defs = parse_c_functions(wasm_c_files, only_keepalive=True)
    bridge_exports = parse_bridge_exports()
    bridge_set = set(bridge_exports)
    wasm_set = set(wasm_defs.keys())

    if len(bridge_exports) != len(bridge_set):
        dups = sorted({x for x in bridge_exports if bridge_exports.count(x) > 1})
        errors.append(f"Duplicate entries in wasm/bridge.mjs WASM_C_EXPORTS: {dups}")

    missing_in_bridge = sorted(wasm_set - bridge_set)
    extra_in_bridge = sorted(bridge_set - wasm_set)
    if missing_in_bridge:
        errors.append(f"Wasm exports in mbt_ffmpeg_wasm.c missing from wasm/bridge.mjs: {missing_in_bridge}")
    if extra_in_bridge:
        errors.append(f"Exports in wasm/bridge.mjs missing from wasm/mbt_ffmpeg_wasm.c: {extra_in_bridge}")

    js_refs, js_call_sites = parse_js_wasm_calls()
    missing_js_refs = sorted(js_refs - wasm_set)
    if missing_js_refs:
        errors.append(f"mbt_wasm_* symbols referenced in *_js.mbt but not exported by wasm/mbt_ffmpeg_wasm.c: {missing_js_refs}")

    for site in js_call_sites:
        sym = site["sym"]
        if sym not in wasm_defs:
            continue
        expected = wasm_defs[sym]["params_count"]
        if site["arity"] != expected:
            errors.append(
                f"Wasm call arity mismatch in {site['file']}: {site['helper']}(\"{sym}\", ...) "
                f"passes {site['arity']} args, but C expects {expected} ({wasm_defs[sym]['signature']})"
            )

    # 3. Strict C prototype/header compile check
    if not args.skip_compile:
        errors.extend(run_strict_c_compile_check(c_files, wasm_c))

    # 4. Build deterministic manifest
    mbti_api = parse_public_mbti()
    total_public_apis = sum(len(v) for v in mbti_api.values())
    manifest = {
        "schema_version": 1,
        "summary": {
            "native_c_symbols": len(c_defs),
            "native_extern_c_decls": len(native_decls),
            "native_unused_c_symbols": len(unused_c_syms),
            "wasm_c_symbols": len(wasm_defs),
            "wasm_bridge_exports": len(bridge_exports),
            "wasm_js_call_sites_checked": len(js_call_sites),
            "moonbit_packages": len(mbti_api),
            "moonbit_public_apis": total_public_apis,
        },
        "native_c_symbols": {
            sym: {
                "file": c_defs[sym]["file"],
                "params_count": c_defs[sym]["params_count"],
                "signature": c_defs[sym]["signature"],
            }
            for sym in sorted(c_defs)
        },
        "native_unused_c_symbols": unused_c_syms,
        "wasm_c_symbols": {
            sym: {
                "params_count": wasm_defs[sym]["params_count"],
                "signature": wasm_defs[sym]["signature"],
            }
            for sym in sorted(wasm_defs)
        },
        "moonbit_public_api": mbti_api,
    }
    rendered = json.dumps(manifest, indent=2, sort_keys=True) + "\n"

    if errors:
        print(f"check-abi: FAILED with {len(errors)} error(s):", file=sys.stderr)
        for e in errors:
            print(f"  - {e}", file=sys.stderr)
        return 1

    if args.update:
        MANIFEST_PATH.write_text(rendered, encoding="utf-8")
        print(f"check-abi: updated {MANIFEST_PATH.relative_to(ROOT)}")
    else:
        if not MANIFEST_PATH.exists():
            print(
                f"check-abi: {MANIFEST_PATH.relative_to(ROOT)} missing; run python3 scripts/check-abi.py --update",
                file=sys.stderr,
            )
            return 1
        existing = MANIFEST_PATH.read_text(encoding="utf-8")
        if existing != rendered:
            diff = "".join(
                difflib.unified_diff(
                    existing.splitlines(keepends=True),
                    rendered.splitlines(keepends=True),
                    fromfile="abi-manifest.json (committed)",
                    tofile="abi-manifest.json (live)",
                    n=2,
                )
            )
            print("check-abi: ABI/API manifest drift detected! Run python3 scripts/check-abi.py --update if intentional:\n", file=sys.stderr)
            print(diff[:8000], file=sys.stderr)
            return 1

    s = manifest["summary"]
    print(
        f"check-abi: OK "
        f"(native C={s['native_c_symbols']}, extern C={s['native_extern_c_decls']}, "
        f"unused C={s['native_unused_c_symbols']}, wasm C={s['wasm_c_symbols']}, "
        f"bridge={s['wasm_bridge_exports']}, wasm call sites={s['wasm_js_call_sites_checked']}, "
        f"public MoonBit APIs={s['moonbit_public_apis']} across {s['moonbit_packages']} pkgs)"
    )
    if unused_c_syms:
        print(f"check-abi: note — unused non-static C symbols ({len(unused_c_syms)}): {', '.join(unused_c_syms)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
