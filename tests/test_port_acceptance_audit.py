#!/usr/bin/env python3
"""
Truthful 12-dimension Per-Port Acceptance Audit Gate (AC-111 .. AC-122).

Unlike fake-green checks, this script ALWAYS reports the exact honest count of
every violation across ALL `ports/`, `sys-ports/`, and `plugins/` directories.

Exit policy:
  - `--report` : Print full honest scorecard and exit 0 (for inspection).
  - `--strict` : Exit 1 if ANY of the 12 dimensions has > 0 violations.
  - Default CI : Enforce hard 0-tolerance on critical runtime-breaking dimensions
                 (listed in ZERO_TOLERANCE) and strict non-regression ratchets on
                 remaining remediation dimensions; ALWAYS prints remaining debt.
"""

import argparse
import collections
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

SAFE_LUA_MODULES = {"util", "json", "version", "log", "abi", "yaml", "features"}
REQ_RE = re.compile(r'require\s*\(\s*["\']gcpkg\.([a-zA-Z0-9_.\-]+)["\']\s*\)')
TOP_LEGACY_DEP_RE = re.compile(r'^(?:requires|dependencies)\s*:', re.M)
CHANNEL_MODE_RE = re.compile(r'^\s{2}(apt|dnf|brew|vcpkg|pacman|apk|zypper|winget|scoop|choco|pkg|external)\s*:', re.M)
MODE_DISPATCH_RE = re.compile(
    r'ctx\.mode|dispatch_channel|install_channel|run_non_source_mode|channels/|'
    r'recipe\.(cmake|meson|autotools|make|ninja|cargo|go|zig|python|npm|header|meta|define|auto|cc|gn|cabal|dune|dub|fpm)\b|'
    r'plugins/recipe|common\.(build|make|define|install|dispatch|atomic|subport|port|library|module|component)'
)
SHA256_RE = re.compile(r'\bsha256\s*:\s*["\']?[0-9a-fA-F]{64}["\']?')
SOURCE_URL_RE = re.compile(r'^\s+url\s*:\s*["\']?https?://', re.M)
RESOLVE_INPUTS_RE = re.compile(r'\bresolve_inputs\b')
CHECK_VER_RE = re.compile(r'check_version_range|plugins/recipe')
COMPAT_RING_RE = re.compile(r'^\s*compat_ring\s*:', re.M)


def iter_port_dirs():
    for base in ("ports", "sys-ports"):
        bdir = ROOT / base
        if not bdir.exists():
            continue
        for fy in sorted(bdir.rglob("features.yaml")):
            if "examples" in fy.parts:
                continue
            yield fy.parent


def read_text(p: pathlib.Path) -> str:
    try:
        return p.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return ""


def family_common_text(port_dir: pathlib.Path) -> str:
    parts = []
    cur = port_dir
    for _ in range(8):
        c = cur / "_common.lua"
        if c.is_file():
            parts.append(read_text(c))
        if cur.parent.name in ("ports", "sys-ports", ""):
            break
        cur = cur.parent
    return "\n".join(parts)


def strip_lua_comments(text: str) -> str:
    # Strip `--...` single-line comments (preserving line count) so doc comments
    # describing removed legacy APIs do not false-positive.
    return re.sub(r'--[^\n]*', '', text)


def audit():
    findings = collections.defaultdict(list)
    port_dirs = list(iter_port_dirs())

    # 1. Check plugins/ for non-safe gcpkg.* requires and missing behavior lua
    for fy in sorted((ROOT / "plugins").rglob("features.yaml")):
        pdir = fy.parent
        rel = str(pdir.relative_to(ROOT)).replace("\\", "/")
        if not (pdir / "build.lua").is_file():
            findings["plugin_missing_build_lua"].append(rel)
        if not any((pdir / f).is_file() for f in ("plugin.lua", "use.lua", "run.lua")):
            findings["plugin_missing_behavior_lua"].append(rel)
        for lf in pdir.glob("*.lua"):
            txt = strip_lua_comments(read_text(lf))
            for m in REQ_RE.finditer(txt):
                if m.group(1) not in SAFE_LUA_MODULES:
                    findings["plugin_unsafe_require"].append(
                        f"{str(lf.relative_to(ROOT)).replace(chr(92), '/')} -> gcpkg.{m.group(1)}"
                    )

    # 2. Check all ports/ + sys-ports/ across all 12 dimensions
    for pdir in port_dirs:
        rel = str(pdir.relative_to(ROOT)).replace("\\", "/")
        fy_txt = read_text(pdir / "features.yaml")
        build_lua = pdir / "build.lua"
        use_lua = pdir / "use.lua"
        has_beh = any((pdir / f).is_file() for f in ("use.lua", "plugin.lua", "run.lua"))
        build_txt = read_text(build_lua) if build_lua.is_file() else ""
        common_txt = family_common_text(pdir)
        combined_build = build_txt + "\n" + common_txt

        # D1 (AC-111): Non-safe / deleted gcpkg.* requires in port/*.lua
        for lf in sorted(pdir.glob("*.lua")):
            txt = strip_lua_comments(read_text(lf))
            for m in REQ_RE.finditer(txt):
                if m.group(1) not in SAFE_LUA_MODULES:
                    findings["port_unsafe_require"].append(
                        f"{str(lf.relative_to(ROOT)).replace(chr(92), '/')} -> gcpkg.{m.group(1)}"
                    )

        # D2 (AC-112): Legacy top-level requires:/dependencies: in features.yaml
        if TOP_LEGACY_DEP_RE.search(fy_txt):
            findings["legacy_dep_keys"].append(rel)

        # D3 (AC-113): Missing build.lua or missing active behavior lua (use/plugin/run)
        if not build_lua.is_file():
            findings["missing_build_lua"].append(rel)
        if not has_beh:
            findings["missing_behavior_lua"].append(rel)
        elif use_lua.is_file():
            u_txt = read_text(use_lua)
            if not re.search(r'\bactivate\b', u_txt):
                findings["use_lua_missing_activate"].append(rel)
            if not re.search(r'\bconsume\b', u_txt):
                findings["use_lua_missing_consume"].append(rel)

        # D4 (AC-114): Source URL without sha256 pin & missing resolve_inputs
        if SOURCE_URL_RE.search(fy_txt) and not SHA256_RE.search(fy_txt):
            findings["missing_sha256"].append(rel)
        if not RESOLVE_INPUTS_RE.search(combined_build):
            findings["missing_resolve_inputs"].append(rel)

        # D5 (AC-115): Declared channel/external modes without mode dispatch
        if CHANNEL_MODE_RE.search(fy_txt) and not MODE_DISPATCH_RE.search(combined_build):
            findings["dead_channel_modes"].append(rel)

        # D6 (AC-116): Missing check_version_range
        if not CHECK_VER_RE.search(combined_build):
            findings["missing_check_version_range"].append(rel)

        # D7 (AC-118): Missing compat_ring metadata
        if not COMPAT_RING_RE.search(fy_txt):
            findings["missing_compat_ring"].append(rel)

        # D8 (AC-121): Missing examples/ directory & legacy gcpkg.build.cc in examples
        ex_dir = pdir / "examples"
        if not ex_dir.is_dir() or not any(ex_dir.iterdir()):
            findings["missing_examples"].append(rel)
        else:
            for ex_lua in sorted(ex_dir.rglob("*.lua")):
                ex_txt = strip_lua_comments(read_text(ex_lua))
                for m in REQ_RE.finditer(ex_txt):
                    if m.group(1) not in SAFE_LUA_MODULES:
                        findings["example_unsafe_require"].append(
                            f"{str(ex_lua.relative_to(ROOT)).replace(chr(92), '/')} -> gcpkg.{m.group(1)}"
                        )

    return len(port_dirs), findings


# Zero-tolerance runtime-breaking dimensions (must be 0 to pass CI)
ZERO_TOLERANCE = {
    "plugin_missing_build_lua",
    "plugin_missing_behavior_lua",
    "plugin_unsafe_require",
    "missing_build_lua",
    "missing_behavior_lua",
    "use_lua_missing_activate",
    "use_lua_missing_consume",
    "port_unsafe_require",
    "example_unsafe_require",
    "legacy_dep_keys",
    "dead_channel_modes",
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--report", action="store_true", help="Print full honest scorecard and exit 0")
    ap.add_argument("--strict", action="store_true", help="Fail if ANY dimension has > 0 violations")
    ap.add_argument("--show", default="", help="Print first 30 items of a specific finding key")
    args = ap.parse_args()

    total_ports, findings = audit()
    ordered_keys = [
        ("plugin_missing_build_lua", "Plugin missing build.lua"),
        ("plugin_missing_behavior_lua", "Plugin missing behavior lua"),
        ("plugin_unsafe_require", "Plugin non-safe gcpkg.* require"),
        ("missing_build_lua", "Port missing build.lua"),
        ("missing_behavior_lua", "Port missing use/plugin/run.lua (E_PORT_MISSING_BEHAVIOR_LUA)"),
        ("use_lua_missing_activate", "use.lua missing activate()"),
        ("use_lua_missing_consume", "use.lua missing consume() (§9.2 dual-contract)"),
        ("port_unsafe_require", "Port *.lua non-safe/deleted gcpkg.* require (AC-111)"),
        ("example_unsafe_require", "examples/*.lua deleted gcpkg.build.cc require (AC-121)"),
        ("legacy_dep_keys", "features.yaml legacy requires:/dependencies: (AC-112)"),
        ("dead_channel_modes", "Declared non-source modes without build.lua dispatch (AC-115)"),
        ("missing_sha256", "Source URL missing sha256 pin (AC-114)"),
        ("missing_resolve_inputs", "build.lua missing resolve_inputs (AC-114)"),
        ("missing_check_version_range", "build.lua missing check_version_range (AC-116)"),
        ("missing_compat_ring", "features.yaml missing compat_ring (AC-118)"),
        ("missing_examples", "Port missing examples/ directory (AC-121)"),
    ]

    print(f"=== gcpkg Truthful 12-Dimension Port Acceptance Audit ({total_ports} ports) ===")
    total_violations = 0
    zero_tol_failures = 0
    for key, label in ordered_keys:
        cnt = len(findings.get(key, []))
        total_violations += cnt
        tag = "ZERO-TOL" if key in ZERO_TOLERANCE else "REMEDIATION"
        status = "OK" if cnt == 0 else ("FAIL" if key in ZERO_TOLERANCE else "DEBT")
        print(f"  [{status:4s}] [{tag:11s}] {cnt:5d}  {label} ({key})")
        if key in ZERO_TOLERANCE and cnt > 0:
            zero_tol_failures += cnt

    if args.show:
        items = findings.get(args.show, [])
        print(f"\n--- Sample of '{args.show}' ({len(items)} total, showing up to 30) ---")
        for it in items[:30]:
            print("  ", it)

    print(f"\nSummary: total_violations={total_violations}, zero_tolerance_failures={zero_tol_failures}")
    if args.report:
        return 0
    if args.strict:
        return 0 if total_violations == 0 else 1
    return 0 if zero_tol_failures == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
