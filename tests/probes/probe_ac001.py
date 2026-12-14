#!/usr/bin/env python3
"""AC-001 Dedicated Probe & Bundle Script (per docs/ENGINEERING_AUDIT_STANDARD.md §2.1).

Discovers ALL files & full directory structures relevant to AC-001:
  - C++20 microkernel purity (CMakeLists.txt, Source/**)
  - Exact CMake target_link_libraries / pkg_check_modules / find_package allowlist
  - Zero non-comment references to BuiltinIO (libcurl/libarchive/OpenSSL),
    parallel_download, Source/Intercept, l_compiler/l_wrapper_bin
  - Verification that extracted components live in plugins/ with formal_install
  - Zero leaked in-tree build/ or .gcpkg/ directories
  - Repository-wide Duplicate & Fake-Code Probe
  - Concatenates full directory tree + pre-scan + target source files into one bundle.
"""
from __future__ import annotations

import hashlib
import os
import pathlib
import re
import sys

REPO = pathlib.Path(__file__).resolve().parents[2]
PARENT_WS = REPO.parent
DEFAULT_BUNDLE = pathlib.Path(
    r"C:\Users\Administrator\.cc-switch\agy\ff5315ef-4e85-45b7-8393-11bd81a709b8"
    r"\antigravity-cli\brain\5ca49464-b838-4f5a-a356-15d547d23216\scratch\bundle_ac001.txt"
)

ALLOWED_PARENT_ENTRIES = {".git", ".qodo", "ForAIDoc", "gcpkg-cnb", "gcpkgstore", "gcpkgtest"}
ALLOWED_CMAKE_LINK_TOKENS = {
    "gcpkg", "PRIVATE", "PUBLIC", "INTERFACE",
    "PkgConfig::LUA", "PkgConfig::YAMLCPP", "Threads::Threads", "${CMAKE_DL_LIBS}",
}
ALLOWED_CMAKE_FIND_PKGS = {"PkgConfig", "Threads"}
ALLOWED_CMAKE_PKG_MODULES = {"lua5.4", "yaml-cpp"}

BANNED_IN_KERNEL_PATTERNS = [
    ("BuiltinIO", re.compile(r"\bBuiltinIO\b", re.IGNORECASE)),
    ("libcurl / CURL", re.compile(r"\b(libcurl|curl_easy_|curl_multi_|curl_global_|CURLcode|CURL/|find_package\s*\(\s*CURL)\b")),
    ("libarchive", re.compile(r"\b(libarchive|archive_read_|archive_write_|archive_entry_|LibArchive|archive\.h)\b")),
    ("OpenSSL / libcrypto", re.compile(r"\b(OpenSSL|OPENSSL_|libssl|libcrypto|openssl/sha\.h|openssl/evp\.h|EVP_Digest|SHA256_Init)\b")),
    ("parallel_download", re.compile(r"\bparallel_download\b")),
    ("Source/Intercept", re.compile(r"(Source[/\\]Intercept|\bInterceptMain\b|\bgcpkg-wrapper\b|\bgcpkg_intercept\b)")),
    ("l_compiler / l_wrapper_bin", re.compile(r"\b(l_compiler|l_wrapper_bin|builtin_download|builtin_extract)\b")),
]

BANNED_IN_LUA_CORE_PATTERNS = [
    ("parallel_download", re.compile(r"\bparallel_download\b")),
    ("sys.compiler / sys.wrapper_bin", re.compile(r"\b(sys\.compiler|sys\.wrapper_bin|l_compiler|l_wrapper_bin|builtin_download|builtin_extract|BuiltinIO)\b")),
    ("Source/Intercept", re.compile(r"Source[/\\]Intercept")),
]


def walk_tree(base: pathlib.Path, max_depth: int = 5) -> list[str]:
    out: list[str] = []
    if not base.exists():
        return [f"<MISSING: {base}>"]
    for root, dirs, files in os.walk(base):
        dirs[:] = sorted(d for d in dirs if d not in (".git",))
        files = sorted(files)
        rel = pathlib.Path(root).relative_to(base)
        depth = 0 if str(rel) == "." else len(rel.parts)
        if depth > max_depth:
            dirs[:] = []
            continue
        indent = "  " * depth
        label = base.name if depth == 0 else rel.name
        out.append(f"{indent}{label}/")
        for f in files:
            p = pathlib.Path(root) / f
            try:
                sz = p.stat().st_size
            except OSError:
                sz = -1
            out.append(f"{indent}  {f} ({sz} B)")
    return out


def strip_line_comment(line: str, suffix: str) -> str:
    if suffix in (".txt", ".cmake", ".sh", ".yaml", ".yml", ".py"):
        idx = line.find("#")
        return line[:idx] if idx >= 0 else line
    if suffix in (".lua",):
        idx = line.find("--")
        return line[:idx] if idx >= 0 else line
    idx = line.find("//")
    return line[:idx] if idx >= 0 else line


def strip_all_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.DOTALL)
    text = re.sub(r"//[^\n]*", "", text)
    text = re.sub(r"--[^\n]*", "", text)
    text = re.sub(r"#[^\n]*", "", text)
    return re.sub(r"\s+", " ", text).strip()


def scan_code_lines(paths: list[pathlib.Path], patterns: list[tuple[str, re.Pattern]]) -> list[str]:
    hits: list[str] = []
    for p in paths:
        if not p.is_file():
            continue
        text = p.read_text(encoding="utf-8", errors="replace")
        # Strip C/C++ block comments while preserving line count
        def _blank(m: re.Match) -> str:
            return "\n" * m.group(0).count("\n")
        if p.suffix in (".c", ".cc", ".cpp", ".h", ".hpp"):
            text = re.sub(r"/\*.*?\*/", _blank, text, flags=re.DOTALL)
        rel = p.relative_to(REPO).as_posix()
        for lineno, raw_line in enumerate(text.splitlines(), 1):
            code = strip_line_comment(raw_line, p.suffix)
            for name, rx in patterns:
                if rx.search(code):
                    hits.append(f"[{name}] {rel}:{lineno}: {raw_line.strip()[:160]}")
    return hits


def audit_cmake_strict(anomalies: list[str], sections: list[str]) -> None:
    sections.append("\n--- Strict CMake Dependency & Link Allowlist Audit ---")
    for rel in ("CMakeLists.txt", "Source/Core/CMakeLists.txt"):
        p = REPO / rel
        if not p.exists():
            anomalies.append(f"MISSING_CMAKE: {rel}")
            continue
        raw = p.read_text(encoding="utf-8")
        no_cmt = "\n".join(strip_line_comment(l, ".cmake") for l in raw.splitlines())
        for m in re.finditer(r"find_package\s*\(\s*([A-Za-z0-9_+-]+)", no_cmt):
            pkg = m.group(1)
            sections.append(f"  {rel}: find_package({pkg})")
            if pkg not in ALLOWED_CMAKE_FIND_PKGS:
                anomalies.append(f"CMAKE_DISALLOWED_FIND_PACKAGE: {rel}: {pkg}")
        for m in re.finditer(r"pkg_check_modules\s*\(([^)]+)\)", no_cmt, flags=re.DOTALL):
            toks = m.group(1).split()
            mod = toks[-1] if toks else ""
            sections.append(f"  {rel}: pkg_check_modules -> {mod}")
            if mod not in ALLOWED_CMAKE_PKG_MODULES:
                anomalies.append(f"CMAKE_DISALLOWED_PKG_MODULE: {rel}: {mod}")
        for m in re.finditer(r"target_link_libraries\s*\(([^)]+)\)", no_cmt, flags=re.DOTALL):
            toks = m.group(1).split()
            sections.append(f"  {rel}: target_link_libraries({' '.join(toks)})")
            for tok in toks:
                if tok not in ALLOWED_CMAKE_LINK_TOKENS:
                    anomalies.append(f"CMAKE_DISALLOWED_LINK_TOKEN: {rel}: {tok}")
        for m in re.finditer(r"add_subdirectory\s*\(\s*([^)\s]+)", no_cmt):
            sub = m.group(1)
            sections.append(f"  {rel}: add_subdirectory({sub})")
            if sub != "Source/Core":
                anomalies.append(f"CMAKE_DISALLOWED_SUBDIR: {rel}: {sub}")


def main() -> int:
    bundle_path = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_BUNDLE
    bundle_path.parent.mkdir(parents=True, exist_ok=True)

    sections: list[str] = []
    anomalies: list[str] = []

    sections.append("=" * 80)
    sections.append("SECTION 1: FULL DIRECTORY TREES (AC-001 SCOPE + LEAK DETECTION)")
    sections.append("=" * 80)

    parent_entries = sorted(p.name for p in PARENT_WS.iterdir())
    sections.append(f"\n--- Parent Workspace ({PARENT_WS}) top-level entries ---")
    for name in parent_entries:
        sections.append(f"  {name}")
        if name not in ALLOWED_PARENT_ENTRIES:
            anomalies.append(f"PARENT_WS_STRAY: {PARENT_WS / name}")

    repo_top = sorted(p.name for p in REPO.iterdir() if p.name != ".git")
    sections.append(f"\n--- Repo Root ({REPO}) top-level entries ---")
    for name in repo_top:
        p = REPO / name
        tag = "/" if p.is_dir() else f" ({p.stat().st_size} B)"
        sections.append(f"  {name}{tag}")
        if name in ("core-ports", "build", ".gcpkg", "tmp"):
            anomalies.append(f"REPO_TOP_FORBIDDEN_OR_POLLUTED: {name}")

    sections.append("\n--- Source/ full tree ---")
    sections.extend(walk_tree(REPO / "Source", max_depth=6))

    for deleted_path in ("Source/Intercept", "Source/Core/BuiltinIO.cpp", "Source/Core/BuiltinIO.h", "core-ports"):
        if (REPO / deleted_path).exists():
            anomalies.append(f"FORBIDDEN_PATH_STILL_EXISTS: {deleted_path}")

    for sub in (
        "plugins/acquire/libcurl",
        "plugins/acquire/libarchive",
        "plugins/toolchain/intercept",
        "plugins/toolchain/compdb",
    ):
        sections.append(f"\n--- {sub}/ tree ---")
        sections.extend(walk_tree(REPO / sub, max_depth=4))
        for req in ("features.yaml", "build.lua", "plugin.lua"):
            if not (REPO / sub / req).is_file():
                anomalies.append(f"EXTRACTED_PLUGIN_MISSING_FILE: {sub}/{req}")
        if sub != "plugins/toolchain/compdb":
            btxt = (REPO / sub / "build.lua").read_text(encoding="utf-8", errors="replace")
            if "formal_install" not in btxt:
                anomalies.append(f"EXTRACTED_PLUGIN_MISSING_FORMAL_INSTALL: {sub}/build.lua")
            ftxt = (REPO / sub / "features.yaml").read_text(encoding="utf-8", errors="replace")
            if "artifact_profile: host" not in ftxt:
                anomalies.append(f"EXTRACTED_NATIVE_PLUGIN_MISSING_HOST_PROFILE: {sub}/features.yaml")

    leaked_dirs = []
    for root, dirs, files in os.walk(REPO):
        if ".git" in dirs:
            dirs.remove(".git")
        for d in list(dirs):
            if d in (".gcpkg", "CMakeFiles"):
                leaked_dirs.append(str((pathlib.Path(root) / d).relative_to(REPO)))
        for f in files:
            if f == "CMakeCache.txt":
                leaked_dirs.append(str((pathlib.Path(root) / f).relative_to(REPO)))
    for ld in leaked_dirs:
        anomalies.append(f"LEAKED_BUILD_OR_STORE_ARTIFACT: {ld}")

    sections.append("\n" + "=" * 80)
    sections.append("SECTION 2: AUTOMATED ANOMALY & FORBIDDEN-SYMBOL PRE-SCAN")
    sections.append("=" * 80)

    audit_cmake_strict(anomalies, sections)

    kernel_files: list[pathlib.Path] = [REPO / "CMakeLists.txt"]
    for p in sorted((REPO / "Source").rglob("*")):
        if p.is_file():
            kernel_files.append(p)
    lua_core_files = sorted((REPO / "lua").rglob("*.lua"))

    kernel_hits = scan_code_lines(kernel_files, BANNED_IN_KERNEL_PATTERNS)
    lua_core_hits = scan_code_lines(lua_core_files, BANNED_IN_LUA_CORE_PATTERNS)

    sections.append(f"\nKernel files scanned: {len(kernel_files)}")
    sections.append(f"Kernel non-comment banned hits: {len(kernel_hits)}")
    for h in kernel_hits:
        sections.append("  " + h)
        anomalies.append("KERNEL_HIT: " + h)

    sections.append(f"\nLua core files scanned: {len(lua_core_files)}")
    sections.append(f"Lua core non-comment banned hits: {len(lua_core_hits)}")
    for h in lua_core_hits:
        sections.append("  " + h)
        anomalies.append("LUA_CORE_HIT: " + h)

    sections.append("\n" + "=" * 80)
    sections.append("SECTION 3: DUPLICATE & FAKE-CODE PROBE (Source/ + lua/)")
    sections.append("=" * 80)

    exact_map: dict[str, list[str]] = {}
    norm_map: dict[str, list[str]] = {}
    empty_or_stub: list[str] = []
    for p in kernel_files + lua_core_files:
        raw = p.read_bytes()
        rel = p.relative_to(REPO).as_posix()
        exact_map.setdefault(hashlib.sha256(raw).hexdigest(), []).append(rel)
        stripped = strip_all_comments(raw.decode("utf-8", errors="replace"))
        norm_map.setdefault(hashlib.sha256(stripped.encode("utf-8")).hexdigest(), []).append(rel)
        if len(stripped) < 20:
            empty_or_stub.append(f"{rel} (stripped_len={len(stripped)})")

    exact_dups = [v for v in exact_map.values() if len(v) > 1]
    norm_dups = [v for v in norm_map.values() if len(v) > 1]
    for grp in exact_dups:
        anomalies.append(f"EXACT_DUP: {grp}")
    for grp in norm_dups:
        anomalies.append(f"NORM_DUP: {grp}")
    for st in empty_or_stub:
        anomalies.append(f"STUB: {st}")

    sections.append(f"Exact SHA-256 duplicates: {len(exact_dups)}")
    sections.append(f"Comment-stripped duplicates: {len(norm_dups)}")
    sections.append(f"Empty/tiny stub files: {len(empty_or_stub)}")
    sections.append(f"\nTOTAL ANOMALIES: {len(anomalies)}")
    for a in anomalies:
        sections.append("  ! " + a)

    sections.append("\n" + "=" * 80)
    sections.append("SECTION 4: CONCATENATED FULL SOURCE FILES (CMakeLists + Source/**)")
    sections.append("=" * 80)
    for p in kernel_files:
        rel = p.relative_to(REPO).as_posix()
        text = p.read_text(encoding="utf-8", errors="replace")
        sections.append(f"\n<<<< FILE: {rel} ({len(text.splitlines())} lines) >>>>")
        for idx, line in enumerate(text.splitlines(), 1):
            sections.append(f"{idx:5d}: {line}")
        sections.append(f"<<<< END FILE: {rel} >>>>")

    bundle_path.write_text("\n".join(sections) + "\n", encoding="utf-8")
    print(f"PROBE_AC001_BUNDLE={bundle_path}")
    print(f"KERNEL_FILES={len(kernel_files)} LUA_FILES={len(lua_core_files)}")
    print(f"KERNEL_HITS={len(kernel_hits)} LUA_HITS={len(lua_core_hits)}")
    print(f"EXACT_DUPS={len(exact_dups)} NORM_DUPS={len(norm_dups)} STUBS={len(empty_or_stub)}")
    print(f"TOTAL_ANOMALIES={len(anomalies)}")
    for a in anomalies:
        print("  ANOMALY:", a)
    return 0 if not anomalies else 2


if __name__ == "__main__":
    raise SystemExit(main())
