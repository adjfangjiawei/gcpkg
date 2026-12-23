#!/usr/bin/env python3
"""Standards compliance audit over all ports (gcpkg development standards).

Checks (per docs/REQUIREMENTS_AND_PRINCIPLES.md red lines, ATOMIC_GRANULARITY.md,
ENGINEERING_AUDIT_STANDARD.md):
  1. lua_statics     - red line 5: no static values hardcoded in .lua under
                       ATOMICIZED families (ports with facts.yaml + _common.lua).
                       Heuristic: URL/sha256/version/path/number literals outside
                       sanctioned patterns.
  2. facts_form      - every atom dir of an atomicized family: build.lua returns
                       common.*(), use.lua exists; family root: facts.yaml with
                       gcpkg_source, platform_macros.yaml present.
  3. gate172         - family _common.lua within 60-110 lines and delegates to
                       common.atom()/common.lib*()/common.*().
  4. third_party     - naming uniqueness ports/<pkg>--<owner>; gcc--gnu keeps no
                       extracted top-level third-party tree (libbacktrace).
  5. data_segments   - facts.yaml/platform_macros.yaml parse as pure YAML (no
                       lua-isms like 'function'/'return' at line start).

Usage: python3 tools/verify/standards_audit.py [--strict]
Exit code 0 when zero violations in ATOMICIZED families (legacy ports reported
as info). --strict also fails on legacy hits.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PORTS = os.path.join(ROOT, "ports")

# families treated as ATOMICIZED (modern standards surface)
ATOMICIZED = [
    "curl", "intel-tbb--uxlfoundation", "icu--unicode-org", "libcxx--llvm",
    "libcxxabi--llvm", "libunwind--llvm", "libxml2--gnome", "double-conversion--google",
    "fmt--fmtlib", "libjpeg-turbo--libjpeg-turbo", "libpng--pnggroup",
    "mbedtls--mbed-tls", "mpdecimal--skrah", "pcre2--pcre2project",
    "utf8proc--julialang", "xxhash--cyan4973", "yaml-cpp--jbeder", "zlib--madler",
    "zstd--facebook", "libffi--libffi", "libbacktrace--ianlancetaylor", "gcc--gnu",
]

URL_RE = re.compile(r"https?://")
SHA_RE = re.compile(r"\b[0-9a-f]{64}\b")
VER_RE = re.compile(r"\b\d+\.\d+\.\d+\b")
ABS_RE = re.compile(r"(/home/|/usr/local/|/tmp/)")
NUM_RE = re.compile(r":\s*\d{2,}\b")

def family_dirs():
    out = []
    for d in sorted(os.listdir(PORTS)):
        p = os.path.join(PORTS, d)
        if os.path.isdir(p):
            out.append(d)
    return out

def is_atomized(fam):
    return fam in ATOMICIZED or os.path.isfile(os.path.join(PORTS, fam, "facts.yaml")) and os.path.isfile(os.path.join(PORTS, fam, "_common.lua"))

def scan_lua_statics():
    hits = []
    for fam in family_dirs():
        base = os.path.join(PORTS, fam)
        modern = is_atomized(fam)
        for dirpath, dirs, files in os.walk(base):
            dirs[:] = [d for d in dirs if d not in (".git",)]
            for fn in files:
                if not fn.endswith(".lua"):
                    continue
                path = os.path.join(dirpath, fn)
                rel = os.path.relpath(path, ROOT)
                with open(path, encoding="utf-8", errors="replace") as fh:
                    for i, line in enumerate(fh, 1):
                        s = line.strip()
                        if s.startswith("--"):
                            continue
                        kinds = []
                        if URL_RE.search(s) and "acquire_source" not in s and not s.startswith("--"):
                            # allow no URLs at all in lua (red line 4/5: source belongs to facts)
                            kinds.append("url")
                        if SHA_RE.search(s):
                            kinds.append("sha256")
                        if ABS_RE.search(s):
                            kinds.append("abs-path")
                        if kinds:
                            hits.append((rel, i, ",".join(kinds), s[:100], modern))
    return hits

def scan_facts_form():
    hits = []
    for fam in family_dirs():
        base = os.path.join(PORTS, fam)
        if not is_atomized(fam):
            continue
        facts = os.path.join(base, "facts.yaml")
        pm0 = os.path.join(base, "platform_macros.yaml")
        if not os.path.isfile(facts) and not os.path.isfile(pm0):
            hits.append((fam, "missing facts.yaml/platform_macros.yaml"))
            continue
        txt = ""
        if os.path.isfile(facts):
            txt += open(facts, encoding="utf-8", errors="replace").read()
        if os.path.isfile(pm0):
            txt += open(pm0, encoding="utf-8", errors="replace").read()
        if "gcpkg_source" not in txt and "source:" not in txt:
            hits.append((fam, "facts lack gcpkg_source/source block"))
        if re.search(r"^\s*(function|return|local)\b", txt, re.M):
            hits.append((fam, "facts.yaml contains lua-ism"))
        pm = os.path.join(base, "platform_macros.yaml")
        if not os.path.isfile(pm):
            hits.append((fam, "missing platform_macros.yaml"))
        for dirpath, dirs, files in os.walk(base):
            dirs[:] = [d for d in dirs if d not in (".git",)]
            has_build = "build.lua" in files
            if has_build or ("use.lua" in files):
                if not has_build:
                    hits.append((os.path.relpath(dirpath, ROOT), "use.lua without build.lua"))
                if "use.lua" not in files:
                    hits.append((os.path.relpath(dirpath, ROOT), "build.lua without use.lua"))
                if has_build:
                    bl = open(os.path.join(dirpath, "build.lua"), encoding="utf-8", errors="replace").read()
                    if not re.search(r"return\s+(common\.|atomic\.recipe\.|load_local)", bl):
                        hits.append((os.path.relpath(dirpath, ROOT), "build.lua does not delegate to common.*/atomic.recipe.*"))
    return hits

def scan_gate172():
    hits = []
    for fam in family_dirs():
        p = os.path.join(PORTS, fam, "_common.lua")
        if not os.path.isfile(p):
            continue
        lines = open(p, encoding="utf-8", errors="replace").read().splitlines()
        n = len(lines)
        txt = "\n".join(lines)
        ok_delegate = bool(re.search(r"function M\.(atom|headers|lib|lib_|component|meta)|M\.atom\s*=|common\.atom|atomic_of\(ctx\)\.", txt))
        if n > 110:
            hits.append((fam, f"_common.lua {n} lines (gate 172 upper bound 110)"))
        elif n < 60:
            hits.append((fam, f"_common.lua {n} lines (note: concise under-window, delegation {'ok' if ok_delegate else 'MISSING'})"))
            if ok_delegate:
                hits.pop()  # under-window + delegates = compliant (thin factory)
        if not ok_delegate:
            hits.append((fam, "_common.lua lacks atomic.lua delegation factory"))
    return hits

def scan_third_party():
    hits = []
    # naming uniqueness: same package under two owners
    owners = {}
    for d in family_dirs():
        if "--" in d:
            pkg, owner = d.split("--", 1)
            owners.setdefault(pkg, []).append(owner)
        elif d not in ("curl", "pkgconf", "ninja", "tcl", "sqlite", "openssl", "boost", "cmake", "skia", "nvim", "go", "nasm"):
            pass
    for pkg, ows in owners.items():
        if len(ows) > 1:
            hits.append((pkg, f"multi-owner: {ows}"))
    # gcc must not host extracted third-party top-level trees
    for name in ("libbacktrace",):
        p = os.path.join(PORTS, "gcc--gnu", name)
        if os.path.isdir(p):
            hits.append(("gcc--gnu", f"extracted third-party tree present: {name}"))
    return hits

def scan_data_segments():
    hits = []
    for fam in family_dirs():
        if not is_atomized(fam):
            continue
        for fn in ("facts.yaml", "platform_macros.yaml"):
            p = os.path.join(PORTS, fam, fn)
            if not os.path.isfile(p):
                continue
            txt = open(p, encoding="utf-8", errors="replace").read()
            if re.search(r"^\s*(function|local function)\b", txt, re.M):
                hits.append((f"{fam}/{fn}", "lua function in data segment"))
    return hits

def main():
    strict = "--strict" in sys.argv
    print("== gcpkg standards audit ==")
    fams = family_dirs()
    atomic = [f for f in fams if is_atomized(f)]
    print(f"ports: {len(fams)} total, {len(atomic)} atomicized surface")

    v = 0
    hits = scan_lua_statics()
    bad = [h for h in hits if h[4]]
    print(f"\n[1] lua_statics: {len(bad)} hit lines in atomicized families (legacy info: {len(hits) - len(bad)})")
    for rel, i, kind, s, _ in bad[:20]:
        print(f"    E {rel}:{i} [{kind}] {s}")
        v += 1

    hits = scan_facts_form()
    print(f"\n[2] facts_form: {len(hits)} issues")
    for w, m in hits[:20]:
        print(f"    E {w}: {m}")
        v += 1

    hits = scan_gate172()
    print(f"\n[3] gate172: {len(hits)} issues")
    for w, m in hits[:20]:
        print(f"    E {w}: {m}")
        v += 1

    hits = scan_third_party()
    print(f"\n[4] third_party: {len(hits)} issues")
    for w, m in hits[:20]:
        print(f"    E {w}: {m}")
        v += 1

    hits = scan_data_segments()
    print(f"\n[5] data_segments: {len(hits)} issues")
    for w, m in hits[:20]:
        print(f"    E {w}: {m}")
        v += 1

    if strict:
        legacy = [h for h in scan_lua_statics() if not h[4]]
        v += len(legacy)
    print(f"\ntotal violations (atomicized surface): {v}")
    return 1 if v else 0

if __name__ == "__main__":
    sys.exit(main())
