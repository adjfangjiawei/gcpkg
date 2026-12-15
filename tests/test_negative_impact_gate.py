#!/usr/bin/env python3
"""
tests/test_negative_impact_gate.py

Permanent CI regression gate for adversarial negative-impact checks (N-01 ~ N-10).
Enforces that tightening microkernel isolation, digest checks, atomic refactors,
and port hygiene never leaves broken call sites or silent regressions across the repo.

Exit code 0 <=> 0 negative-impact findings.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path
from typing import Dict, List, Set

REPO = Path(__file__).resolve().parents[1]
findings: Dict[str, List[str]] = {f"N-{i:02d}": [] for i in range(1, 12)}


def strip_lua_comments(src: str) -> str:
    return re.sub(r"--[^\n]*", "", src)


def load_declared_deps(feat_path: Path) -> Set[str]:
    if not feat_path.is_file():
        return set()
    txt = feat_path.read_text(encoding="utf-8", errors="replace")
    return {
        m.group(1)
        for m in re.finditer(
            r"((?:plugins|ports|sys-ports)/[A-Za-z0-9_.+-]+(?:/[A-Za-z0-9_.+-]+)*|@[a-zA-Z0-9_.:-]+)",
            txt,
        )
    }


def main() -> int:
    # N-01: VisibilityClosure tightening (plugin.lua unguarded scope:use() on undeclared deps)
    for pl in sorted((REPO / "plugins").rglob("plugin.lua")):
        feat = pl.parent / "features.yaml"
        declared = load_declared_deps(feat)
        rel = pl.relative_to(REPO).as_posix()
        declared.add(pl.parent.relative_to(REPO).as_posix())
        txt = strip_lua_comments(pl.read_text(encoding="utf-8", errors="replace"))
        for m in re.finditer(r"\bscope[:.]use\(\s*['\"]((?:plugins|ports|sys-ports)/[^'\"]+|@[^'\"]+)['\"]", txt):
            target = m.group(1).split("{")[0].split("[")[0]
            if target.endswith("/"):
                continue
            ls = txt.rfind("\n", 0, m.start()) + 1
            le = txt.find("\n", m.end())
            line = txt[ls:le if le != -1 else len(txt)]
            win = txt[max(0, m.start() - 160):m.start()]
            if "pcall" in line or f'has("{target}")' in win or f"has('{target}')" in win:
                continue
            if target not in declared and not any(d == target or target.startswith(d + "/") for d in declared):
                findings["N-01"].append(f"{rel}: unguarded scope:use('{target}') not declared in features.yaml")

    # N-02: load_local(...) target existence & family_dir containment
    for base in ("lua", "plugins", "sys-ports", "ports"):
        bdir = REPO / base
        if not bdir.is_dir():
            continue
        for lf in sorted(bdir.rglob("*.lua")):
            txt = lf.read_text(encoding="utf-8", errors="replace")
            for m in re.finditer(r'load_local\(\s*["\']([^"\']+)["\']\s*\)', txt):
                arg = m.group(1)
                target = (lf.parent / arg).resolve()
                rel = lf.relative_to(REPO).as_posix()
                if not target.is_file():
                    findings["N-02"].append(f"{rel}: load_local('{arg}') -> missing {target}")
                if arg.count("../") >= 2:
                    try:
                        t_rel = target.relative_to(REPO).as_posix()
                        parts = rel.split("/")
                        if len(parts) >= 2 and not t_rel.startswith("/".join(parts[:2]) + "/"):
                            findings["N-02"].append(f"{rel}: load_local('{arg}') escapes family_dir -> {t_rel}")
                    except Exception as e:
                        findings["N-02"].append(f"{rel}: load_local('{arg}') resolve error: {e}")

    # N-03: Zero dangling references to retired icu4c numbered/misc or openocd/target-other subports
    old_ref_re = re.compile(
        r"icu4c--unicode-org/(?:i18n|uc|io)-[a-z0-9-]+-\d+\b|icu4c--unicode-org/i18n-misc\b|openocd/target-other\b"
    )
    for base in ("Source", "lua", "plugins", "sys-ports", "ports", "docs", "tests"):
        bdir = REPO / base
        if not bdir.is_dir():
            continue
        for p in sorted(bdir.rglob("*")):
            if not p.is_file():
                continue
            if p.suffix not in (".yaml", ".yml", ".lua", ".py", ".md", ".json"):
                continue
            rel = p.relative_to(REPO).as_posix()
            if rel in ("tests/test_atomic_granularity_audit.py", "tests/test_negative_impact_gate.py"):
                continue
            txt = p.read_text(encoding="utf-8", errors="replace")
            for m in old_ref_re.finditer(txt):
                findings["N-03"].append(f"{rel}: dangling retired ref '{m.group(0)}'")
    for fam in ("ports/icu4c--unicode-org", "ports/openocd"):
        for fy in sorted((REPO / fam).rglob("features.yaml")):
            txt = fy.read_text(encoding="utf-8", errors="replace")
            for m in re.finditer(rf"({re.escape(fam)}/[A-Za-z0-9_.-]+)", txt):
                if not (REPO / m.group(1) / "features.yaml").is_file():
                    findings["N-03"].append(f"{fy.relative_to(REPO).as_posix()}: broken subport ref '{m.group(1)}'")

    # N-04: use.lua hygiene (util require, return, zero CPATH/dev-var leak in activate())
    for base in ("ports", "sys-ports", "plugins"):
        for ul in sorted((REPO / base).rglob("use.lua")):
            if "examples" in ul.parts:
                continue
            txt = ul.read_text(encoding="utf-8", errors="replace")
            rel = ul.relative_to(REPO).as_posix()
            if re.search(r"\butil\.", txt) and 'require("gcpkg.util")' not in txt and "require('gcpkg.util')" not in txt:
                findings["N-04"].append(f"{rel}: uses util.* without require('gcpkg.util')")
            if "return " not in txt:
                findings["N-04"].append(f"{rel}: missing return statement")
            act_m = re.search(r"function\s+(?:M\.)?activate\b(.*?)(?:function\s+(?:M\.)?consume\b|return\s+M|\Z)", txt, re.S)
            if act_m:
                for dev_var in ("CPATH", "C_INCLUDE_PATH", "CPLUS_INCLUDE_PATH", "LIBRARY_PATH", "CMAKE_PREFIX_PATH"):
                    if re.search(rf'["\']{dev_var}["\']', act_m.group(1)):
                        findings["N-04"].append(f"{rel}: activate() leaks dev env var {dev_var}")

    # N-05: Zero bare host binary names in microkernel lua/gcpkg/*.lua
    for lf in sorted((REPO / "lua" / "gcpkg").glob("*.lua")):
        txt = strip_lua_comments(lf.read_text(encoding="utf-8", errors="replace"))
        rel = lf.relative_to(REPO).as_posix()
        for m in re.finditer(r"(?:exec\.run|exec\.capture|sys\.exec|sys\.capture)\(\s*\{\s*['\"]([a-zA-Z0-9_.-]+)['\"]", txt):
            if "/" not in m.group(1) and "\\" not in m.group(1):
                findings["N-05"].append(f"{rel}: bare host program '{m.group(1)}' passed to exec/capture")

    # N-06: Every atomic.<fn>() call across ports/ MUST exist in plugins/recipe/atomic.lua
    atomic_txt = (REPO / "plugins" / "recipe" / "atomic.lua").read_text(encoding="utf-8", errors="replace")
    atomic_exports = set(re.findall(r"function\s+M\.([A-Za-z0-9_]+)\s*\(", atomic_txt))
    atomic_exports.update(re.findall(r"M\.([A-Za-z0-9_]+)\s*=", atomic_txt))
    for p in sorted((REPO / "ports").rglob("*.lua")):
        if "examples" in p.parts:
            continue
        txt = strip_lua_comments(p.read_text(encoding="utf-8", errors="replace"))
        if "recipe.atomic" not in txt and "atomic." not in txt:
            continue
        txt_no_str = re.sub(r'"[^"\n]*"|\'[^\'\n]*\'', '""', txt)
        rel = p.relative_to(REPO).as_posix()
        for m in re.finditer(r"\batomic\.([A-Za-z0-9_]+)\s*\(", txt_no_str):
            if m.group(1) not in atomic_exports:
                findings["N-06"].append(f"{rel}: calls nonexistent atomic.{m.group(1)}()")

    # N-07: store.compute_manifest_digest excludes mutable/host-local fields
    store_txt = (REPO / "lua" / "gcpkg" / "store.lua").read_text(encoding="utf-8", errors="replace")
    md_m = re.search(r"function M\.compute_manifest_digest\(.*?\nend", store_txt, re.S)
    md_body = md_m.group(0) if md_m else ""
    for excl in ("prefix", "installed_at", "retired_at", "manifest_digest", "install_state"):
        if f'k ~= "{excl}"' not in md_body:
            findings["N-07"].append(f"lua/gcpkg/store.lua: compute_manifest_digest missing exclusion for `{excl}`")

    # N-08: ImmutableOutputRef empty-string guard (`expContent ~= ""`)
    for rel in ("lua/gcpkg/bus.lua", "lua/gcpkg/plugins.lua", "lua/gcpkg/sandbox.lua"):
        txt = (REPO / rel).read_text(encoding="utf-8", errors="replace")
        if "if expContent and" in txt and 'expContent ~= ""' not in txt:
            findings["N-08"].append(f"{rel}: expContent check missing `~= \"\"` guard")

    # N-09: c-blosc--blosc externalized third-party port IDs exist on disk
    blosc_fy = REPO / "ports" / "c-blosc--blosc" / "features.yaml"
    if blosc_fy.is_file():
        btxt = blosc_fy.read_text(encoding="utf-8", errors="replace")
        for m in re.finditer(r"((?:ports|plugins|sys-ports)/[A-Za-z0-9_.+-]+(?:/[A-Za-z0-9_.+-]+)*)", btxt):
            pid = m.group(1)
            if pid != "ports/c-blosc--blosc" and not (REPO / pid / "features.yaml").is_file():
                findings["N-09"].append(f"ports/c-blosc--blosc/features.yaml: missing dep '{pid}'")

    # N-10: Boundary #79 --strict-purge-host MUST NOT abort --dry-run preview
    port_txt = (REPO / "lua" / "gcpkg" / "port.lua").read_text(encoding="utf-8", errors="replace")
    for m in re.finditer(r"if opts\.strict_purge_host then\s*\n\s*error\([\"'](E_HOST_PACKAGE_[^\"']+)", port_txt):
        findings["N-10"].append(f"lua/gcpkg/port.lua: {m.group(1)} aborts even under --dry-run")

    # N-11: Red Line 1 Microkernel Purity — ZERO hardcoded OS paths, OS names, loader vars,
    # host package managers, or domain vocabulary ANYWHERE in lua/gcpkg/*.lua!
    domain_vocab_re = re.compile(
        r"\b(glibc|musl|ucrt|bionic|libstdc\+\+|libc\+\+|msvc-stl|darwin-libsystem|freebsd-libc"
        r"|nvidia|cuda|GLIBCXX|CXXABI|CPATH|PKG_CONFIG_PATH|CMAKE_PREFIX_PATH|LIBRARY_PATH"
        r"|ACLOCAL_PATH|C_INCLUDE_PATH|CPLUS_INCLUDE_PATH|LD_LIBRARY_PATH|DYLD_LIBRARY_PATH"
        r"|ucrtbase\.dll|msvcp140\.dll|nvidia-smi|remote-prod-glibc231|remote-gpu-cuda|remote-edge-musl"
        r"|apt-get|dpkg|rpm|pacman|zypper|winget|choco|scoop|brew|sudo|doas|pkexec|runas|systemctl|msiexec"
        r"|windows|linux|macos|darwin|freebsd|android)\b",
        re.IGNORECASE,
    )
    os_host_path_re = re.compile(
        r"""(["']/(?:etc|usr|bin|sbin|lib|lib64|libexec|boot|dev|proc|sys|var|opt|root|tmp|system|vendor|library|applications)(?:/[^"']*)?["']|["'][cC]:(?:/[^"']*)?["'])"""
    )
    for lf in sorted((REPO / "lua" / "gcpkg").glob("*.lua")):
        raw_txt = lf.read_text(encoding="utf-8", errors="replace")
        code_txt = strip_lua_comments(raw_txt)
        rel = lf.relative_to(REPO).as_posix()
        for m in domain_vocab_re.finditer(code_txt):
            findings["N-11"].append(f"{rel}: domain/OS vocabulary '{m.group(0)}' leaked into microkernel")
        for m in os_host_path_re.finditer(code_txt):
            findings["N-11"].append(f"{rel}: hardcoded OS path {m.group(0)} leaked into microkernel")

    total = sum(len(v) for v in findings.values())
    print("=== gcpkg Negative-Impact & Regression Convergence Gate (N-01..N-11) ===")
    for k in sorted(findings.keys()):
        status = "OK  " if not findings[k] else "FAIL"
        print(f"  [{status}] {k}: {len(findings[k])} finding(s)")
        for it in findings[k][:20]:
            print(f"         - {it}", file=sys.stderr)
    print(f"Summary: total_negative_findings={total}")
    return 0 if total == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
