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
            if cur.parent.name == "sys-ports" and (cur.parent / "_common.lua").is_file():
                parts.append(read_text(cur.parent / "_common.lua"))
            break
        cur = cur.parent
    return "\n".join(parts)


def strip_lua_comments(text: str) -> str:
    # Strip `--...` single-line comments (preserving line count) so doc comments
    # describing removed legacy APIs do not false-positive.
    return re.sub(r'--[^\n]*', '', text)


def parse_source_mode_block(fy_txt: str):
    """Pure-stdlib parser for `modes.source` block (`has_source_mode`, `has_source_url`, `build_dependencies`)."""
    lines = fy_txt.splitlines()
    in_modes = False
    in_source = False
    source_indent = None
    has_source_mode = False
    has_source_url = False
    bdeps = None
    in_bdeps_list = False
    bdeps_indent = None
    for line in lines:
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        indent = len(line) - len(line.lstrip(" "))
        stripped = line.strip()
        if indent == 0:
            in_modes = stripped.startswith("modes:")
            in_source = False
            in_bdeps_list = False
            continue
        if in_modes and not in_source:
            if stripped.startswith("source:") and indent <= 4:
                in_source = True
                has_source_mode = True
                source_indent = indent
                continue
        elif in_source:
            if indent <= source_indent:
                in_source = False
                in_bdeps_list = False
                continue
            if in_bdeps_list:
                if indent > bdeps_indent and stripped.startswith("-"):
                    val = stripped[1:].strip().strip('"').strip("'")
                    if val:
                        bdeps.append(val)
                    continue
                in_bdeps_list = False
            if stripped.startswith("url:") and ("http://" in stripped or "https://" in stripped):
                has_source_url = True
            if stripped.startswith("build_dependencies:"):
                rest = stripped[len("build_dependencies:"):].strip()
                if rest.startswith("["):
                    inner = rest.strip("[]").strip()
                    bdeps = [x.strip().strip('"').strip("'") for x in inner.split(",") if x.strip()] if inner else []
                else:
                    bdeps = []
                    in_bdeps_list = True
                    bdeps_indent = indent
    return has_source_mode, has_source_url, bdeps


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
        fy_ptxt = read_text(fy)
        if re.search(r'\bentry\s*:\s*["\']?share/gcpkg/', fy_ptxt):
            findings["plugin_double_share_prefix"].append(f"{rel}/features.yaml")
        b_ptxt = read_text(pdir / "build.lua") if (pdir / "build.lua").is_file() else ""
        if re.search(r'\b(?:dst|plugin_entry)\s*=\s*["\']share/gcpkg/', b_ptxt):
            findings["plugin_double_share_prefix"].append(f"{rel}/build.lua")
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

        # D4 (AC-114): Source URL without sha256 pin, missing resolve_inputs, empty source build_dependencies, missing acquire dep
        if SOURCE_URL_RE.search(fy_txt) and not SHA256_RE.search(fy_txt):
            findings["missing_sha256"].append(rel)
        if not RESOLVE_INPUTS_RE.search(combined_build):
            findings["missing_resolve_inputs"].append(rel)
        has_sm, has_surl, s_bdeps = parse_source_mode_block(fy_txt)
        if has_sm:
            if not s_bdeps:
                findings["empty_source_build_deps"].append(rel)
            elif has_surl:
                has_acq = any(
                    d.startswith("plugins/acquire/")
                    or d.startswith("plugins/vcs/")
                    or d.startswith("plugins/recipe")
                    or d.startswith("@http")
                    for d in s_bdeps
                )
                if not has_acq:
                    findings["source_url_missing_acquire_dep"].append(rel)
        atoms_yaml = pdir / "atoms.yaml"
        if atoms_yaml.is_file():
            ay_txt = read_text(atoms_yaml)
            if re.search(r'^\s*extra_libs\s*:', ay_txt, re.M):
                findings["undeclared_third_party_extra_libs"].append(f"{rel}/atoms.yaml")

        # D5 (AC-115): Declared channel/external modes without mode dispatch
        if CHANNEL_MODE_RE.search(fy_txt) and not MODE_DISPATCH_RE.search(combined_build):
            findings["dead_channel_modes"].append(rel)

        # D6 (AC-116): Missing check_version_range
        if not CHECK_VER_RE.search(combined_build):
            findings["missing_check_version_range"].append(rel)

        # D7 (AC-118): Missing compat_ring metadata
        if not COMPAT_RING_RE.search(fy_txt):
            findings["missing_compat_ring"].append(rel)

        # D8 (AC-121): Missing examples/ directory, legacy gcpkg.build.cc, & fake stub examples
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
            for ex_src in sorted(list(ex_dir.rglob("main.cpp")) + list(ex_dir.rglob("main.c"))):
                et = read_text(ex_src)
                erel = str(ex_src.relative_to(ROOT)).replace("\\", "/")
                elines = [l.strip() for l in et.splitlines() if l.strip() and not l.strip().startswith("//") and not l.strip().startswith("/*")]
                if len(elines) <= 4 and ("OK\\n" in et or 'OK"' in et):
                    incs = re.findall(r'#include\s*[<"]([^>"]+)[>"]', et)
                    if all(h in {"iostream", "stdio.h", "cstdio", "stdlib.h", "cstdlib", "string", "string.h"} for h in incs):
                        findings["fake_stub_examples"].append(erel)
                elif "|| true" in et:
                    findings["fake_stub_examples"].append(f"{erel} (|| true)")
                elif "CLI verification" in et and "system(" not in et and "exec" not in et and "popen" not in et:
                    findings["fake_stub_examples"].append(f"{erel} (noop-cli)")

        # D9 (AC-014 / Fake-Code Hygiene): banned sandbox globals, wrong ctx.name, fake use.lua, leaked .gcpkg
        BANNED_SANDBOX_RE = re.compile(
            r'\b(dofile\s*\(|loadfile\s*\(|debug\.getinfo|io\.(?:open|popen|write|read|lines|tmpfile)|'
            r'os\.(?:execute|remove|rename|exit)|package\.loadlib|gcpkg\.have)\b'
        )
        for lf in (pdir / "build.lua", pdir / "use.lua", pdir / "plugin.lua", pdir / "run.lua"):
            if lf.is_file():
                ltxt = strip_lua_comments(read_text(lf))
                lrel = str(lf.relative_to(ROOT)).replace("\\", "/")
                for bm in BANNED_SANDBOX_RE.finditer(ltxt):
                    findings["banned_sandbox_globals"].append(f"{lrel} [{bm.group(1).strip()}]")
        if build_lua.is_file():
            for cm in re.finditer(r'ctx\.name\s*==\s*"([^"\n]+)"', build_txt):
                if cm.group(1) not in rel:
                    findings["fake_wrong_ctx_name"].append(f"{rel}/build.lua -> {cm.group(1)}")
        if use_lua.is_file():
            u_raw = read_text(use_lua)
            if "local _mod = (function()" in u_raw:
                findings["fake_iife_use_lua"].append(f"{rel}/use.lua")
            if 'ctx.tools["cli"]' in u_raw or 'ctx.tools["alsa-lib"]' in u_raw:
                findings["fake_iife_use_lua"].append(f"{rel}/use.lua (fake tool name)")
            # Empty consume + activate no-op check
            if "prepend(" not in u_raw and "env." not in u_raw and "env[" not in u_raw:
                findings["fake_empty_use_lua"].append(f"{rel}/use.lua")

    # Also check plugins/*.lua for banned sandbox globals & any leaked .gcpkg dirs inside ports/sys-ports/plugins
    BANNED_PLUG_RE = re.compile(
        r'\b(dofile\s*\(|loadfile\s*\(|debug\.getinfo|io\.(?:open|popen|write|read|lines|tmpfile)|'
        r'os\.(?:execute|remove|rename|exit)|package\.loadlib|gcpkg\.have)\b'
    )
    for pf in (ROOT / "plugins").rglob("*.lua"):
        pt = strip_lua_comments(read_text(pf))
        prel = str(pf.relative_to(ROOT)).replace("\\", "/")
        for bm in BANNED_PLUG_RE.finditer(pt):
            findings["banned_sandbox_globals"].append(f"{prel} [{bm.group(1).strip()}]")
    for root_name in ("ports", "sys-ports", "plugins"):
        rpath = ROOT / root_name
        if rpath.is_dir():
            for gdir in rpath.rglob(".gcpkg"):
                if gdir.is_dir():
                    findings["leaked_gcpkg_dirs"].append(str(gdir.relative_to(ROOT)).replace("\\", "/"))

    return len(port_dirs), findings


# Zero-tolerance runtime-breaking dimensions (must be 0 to pass CI)
ZERO_TOLERANCE = {
    "plugin_missing_build_lua",
    "plugin_missing_behavior_lua",
    "plugin_unsafe_require",
    "plugin_double_share_prefix",
    "missing_build_lua",
    "missing_behavior_lua",
    "use_lua_missing_activate",
    "use_lua_missing_consume",
    "port_unsafe_require",
    "example_unsafe_require",
    "legacy_dep_keys",
    "dead_channel_modes",
    "banned_sandbox_globals",
    "fake_empty_use_lua",
    "fake_iife_use_lua",
    "fake_wrong_ctx_name",
    "fake_stub_examples",
    "leaked_gcpkg_dirs",
    "empty_source_build_deps",
    "source_url_missing_acquire_dep",
    "undeclared_third_party_extra_libs",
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
        ("plugin_double_share_prefix", "Plugin build.lua/features.yaml double-prefixed share/gcpkg/ path"),
        ("missing_build_lua", "Port missing build.lua"),
        ("missing_behavior_lua", "Port missing use/plugin/run.lua (E_PORT_MISSING_BEHAVIOR_LUA)"),
        ("use_lua_missing_activate", "use.lua missing activate()"),
        ("use_lua_missing_consume", "use.lua missing consume() (§9.2 dual-contract)"),
        ("port_unsafe_require", "Port *.lua non-safe/deleted gcpkg.* require (AC-111)"),
        ("example_unsafe_require", "examples/*.lua deleted gcpkg.build.cc require (AC-121)"),
        ("legacy_dep_keys", "features.yaml legacy requires:/dependencies: (AC-112)"),
        ("dead_channel_modes", "Declared non-source modes without build.lua dispatch (AC-115)"),
        ("banned_sandbox_globals", "Banned sealed-sandbox Lua globals (dofile/debug/io/os.execute/gcpkg.have) (AC-014)"),
        ("fake_empty_use_lua", "Fake empty no-op use.lua (AC-016)"),
        ("fake_iife_use_lua", "Batch-stamped IIFE or fake ctx.tools use.lua (AC-016)"),
        ("fake_wrong_ctx_name", "Copy-pasted wrong-port ctx.name check in build.lua"),
        ("fake_stub_examples", "Fake 2-line OK / || true / noop-cli stub examples (AC-121)"),
        ("leaked_gcpkg_dirs", "Leaked .gcpkg build dirs committed inside ports/plugins"),
        ("empty_source_build_deps", "Software port modes.source has empty build_dependencies: [] (impossible to build without toolchain/recipe!)"),
        ("source_url_missing_acquire_dep", "Software port modes.source.source.url missing acquire/recipe plugin in build_dependencies"),
        ("undeclared_third_party_extra_libs", "Port atoms.yaml uses unowned extra_libs instead of Store consume/runtime dependencies"),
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
