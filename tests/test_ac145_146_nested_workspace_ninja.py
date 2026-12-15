#!/usr/bin/env python3
"""
Live E2E Acceptance Test for Boundary #88:
  - AC-145: Isomorphic Nested Workspaces (recursive workspace.yaml/gcpkg.yaml,
            orthogonal build/consume/runtime deps, private/public VisibilityClosure,
            option inheritance/override, E_WORKSPACE_CYCLE / E_WORKSPACE_INVALID_MEMBER /
            E_WORKSPACE_DUPLICATE_TARGET, and preserved prefix + immutable Store install)
  - AC-146: Two-Phase Dependency-Graph Meta-Build (Phase 1 `gcpkg configure` with
            ZERO compilation -> `build.ninja` + upfront `compile_commands.json` +
            `.clangd` + `gcpkg-graph.json`; Phase 2 `gcpkg build` & standalone
            `ninja -C <build_dir>` + 1-TU incremental rebuild + real 16-atom
            `ports/ninja--ninja-build[mode=source]` build from cached tarball)

All Stores, workspaces, and build outputs live strictly inside
`F:/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac145_146` (zero /tmp or /root writes).
"""
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

REPO_WIN = Path(r"F:\SoftwareDevelop\gcpkg\gcpkg-cnb")
TEST_ROOT_WIN = Path(r"F:\SoftwareDevelop\gcpkg\gcpkgtest\ac-tests\ac145_146")
CACHE_WSL = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgstore/cache"
REPO_WSL = "/mnt/f/SoftwareDevelop/gcpkg/gcpkg-cnb"
GCPKG_WSL = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg"
TEST_ROOT_WSL = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac145_146"

passed = 0
failed = 0


def check(cond: bool, msg: str, detail: str = ""):
    global passed, failed
    if cond:
        passed += 1
        print(f"  [PASS] {msg}")
    else:
        failed += 1
        print(f"  [FAIL] {msg}")
        if detail:
            print(f"         detail (tail): {detail[-1800:]}")


def run_wsl(bash_script: str, timeout: int = 240):
    script = ("set -u\n" + bash_script).replace("\r\n", "\n")
    proc = subprocess.run(
        ["wsl", "bash", "-s"],
        input=script.encode("utf-8"),
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        timeout=timeout,
    )
    out = proc.stdout.decode("utf-8", errors="replace")
    return proc.returncode, out


def write_text(path: Path, content: str):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content.replace("\r\n", "\n"), encoding="utf-8", newline="\n")


def setup_overlay_port(overlay_dir: Path):
    """Create a real local external Store port `ports/ext-hello` (header + static lib + compdb)."""
    pdir = overlay_dir / "ports" / "ext-hello"
    write_text(pdir / "features.yaml", """schema: 2
port: ports/ext-hello
version: "1.0.0"
version_range: "1.0.0..2.0.0"
license: "MIT"
homepage: "https://example.invalid/ext-hello"
description: "Test external Store library port for AC-145/146"
abi_surface: c-abi
default_mode: source

modes:
  source:
    build_dependencies:
      - "plugins/systems/cc[bootstrap]"
    runtime_dependencies: []

features: {}
""")
    write_text(pdir / "use.lua", """local M = {}
function M.consume(ctx, env) end
function M.activate(ctx, env) end
return M
""")
    write_text(pdir / "build.lua", """local util = require("gcpkg.util")
local M = {}

function M.resolve_inputs(ctx)
  return { kind = "synthetic", version = "1.0.0", locked = true, digests = { "ext-hello-1.0.0" } }
end

function M.build(ctx)
  local srcDir = util.join(ctx.build_dir, "src")
  ctx.fs.mkdirs(srcDir)
  ctx.fs.write(util.join(srcDir, "ext_hello.h"), [[#ifndef EXT_HELLO_H
#define EXT_HELLO_H
#ifdef __cplusplus
extern "C" {
#endif
int ext_hello_offset(void);
#ifdef __cplusplus
}
#endif
#endif
]])
  ctx.fs.write(util.join(srcDir, "ext_hello.c"), [[#include "ext_hello.h"
int ext_hello_offset(void) { return 1000; }
]])
  local cc = ctx.use("plugins/systems/cc")
  local outLib = util.join(ctx.prefix, "lib", "libexthello.a")
  cc.static_lib({
    sources = { util.join(srcDir, "ext_hello.c") },
    includes = { srcDir },
    std = "c11",
    pic = true,
    output = outLib,
    cwd = srcDir,
    build_dir = ctx.build_dir,
    exec = ctx.exec,
    env = ctx.env,
    log = ctx.log,
  })
  ctx.fs.mkdirs(util.join(ctx.prefix, "include"))
  ctx.fs.copy(util.join(srcDir, "ext_hello.h"), util.join(ctx.prefix, "include", "ext_hello.h"))
  local fp = ctx.final_prefix or ctx.prefix
  return {
    scope = "store",
    portable = true,
    linkage = "static",
    includes = { util.join(fp, "include") },
    libdirs = { util.join(fp, "lib") },
    libs = { "exthello" },
  }
end

return M
""")


def setup_nested_workspace(ws_root: Path):
    """Create a 3-level isomorphic nested workspace proving VisibilityClosure + external Store dep."""
    # Level 0: root workspace
    write_text(ws_root / "workspace.yaml", """schema: 2
workspace: "root-ws"
version: "1.2.3"
generator: "ninja"
defines:
  - "ROOT_FLAG=7"
members:
  - "libs/core"
  - "libs/wrap"
  - "apps/cli"
""")

    # Level 1: libs/core (nests detail and math)
    write_text(ws_root / "libs" / "core" / "workspace.yaml", """schema: 2
workspace: "core"
members:
  - "detail"
  - "math"
""")

    # Level 2a: libs/core/detail (static_lib, private dep of math)
    detail_dir = ws_root / "libs" / "core" / "detail"
    write_text(detail_dir / "workspace.yaml", """schema: 2
workspace: "detail"
targets:
  - name: "detail"
    kind: "static_lib"
    sources: ["src/detail.c"]
    public_includes: ["include"]
    public_defines: ["PRIVATE_DETAIL_SECRET=1"]
    std: "c11"
    pic: true
    install_headers:
      - { src: "include/detail.h", rel: "detail.h" }
""")
    write_text(detail_dir / "include" / "detail.h", """#ifndef DETAIL_H
#define DETAIL_H
int detail_secret_base(void);
#endif
""")
    write_text(detail_dir / "src" / "detail.c", """#include "detail.h"
int detail_secret_base(void) {
#ifdef PRIVATE_DETAIL_SECRET
  return 11;
#else
  return -999;
#endif
}
""")

    # Level 2b: libs/core/math (static_lib, PRIVATE dep on detail)
    math_dir = ws_root / "libs" / "core" / "math"
    write_text(math_dir / "workspace.yaml", """schema: 2
workspace: "math"
targets:
  - name: "math"
    kind: "static_lib"
    sources: ["src/math.c"]
    public_includes: ["include"]
    public_defines: ["MATH_API_VER=42"]
    std: "c11"
    pic: true
    dependencies:
      - { target: "libs/core/detail:detail", visibility: "private" }
    install_headers:
      - { src: "include/math_api.h", rel: "math_api.h" }
""")
    write_text(math_dir / "include" / "math_api.h", """#ifndef MATH_API_H
#define MATH_API_H
#ifdef __cplusplus
extern "C" {
#endif
int math_compute(int x);
#ifdef __cplusplus
}
#endif
#endif
""")
    write_text(math_dir / "src" / "math.c", """#include "math_api.h"
#include "detail.h"
int math_compute(int x) {
  return x + detail_secret_base() + MATH_API_VER + ROOT_FLAG;
}
""")

    # Level 1b: libs/wrap (shared_lib, PUBLIC dep on math)
    wrap_dir = ws_root / "libs" / "wrap"
    write_text(wrap_dir / "workspace.yaml", """schema: 2
workspace: "wrap"
targets:
  - name: "wrap"
    kind: "shared_lib"
    sources: ["src/wrap.c"]
    public_includes: ["include"]
    std: "c11"
    pic: true
    dependencies:
      - { target: "libs/core/math:math", visibility: "public" }
    install_headers:
      - { src: "include/wrap.h", rel: "wrap.h" }
""")
    write_text(wrap_dir / "include" / "wrap.h", """#ifndef WRAP_H
#define WRAP_H
#ifdef __cplusplus
extern "C" {
#endif
int wrap_run(int x);
#ifdef __cplusplus
}
#endif
#endif
""")
    write_text(wrap_dir / "src" / "wrap.c", """#include "wrap.h"
#include "math_api.h"
int wrap_run(int x) {
  return math_compute(x) * 2;
}
""")

    # Level 1c: apps/cli (executable, depends on wrap + external Store port)
    cli_dir = ws_root / "apps" / "cli"
    write_text(cli_dir / "workspace.yaml", """schema: 2
workspace: "cli"
consume_dependencies:
  - "ports/ext-hello"
targets:
  - name: "cli"
    kind: "executable"
    sources: ["src/main.cpp"]
    std: "c++17"
    dependencies:
      - { target: "libs/wrap:wrap", visibility: "private" }
""")
    write_text(cli_dir / "src" / "main.cpp", """#include <cstdio>
#include "wrap.h"
#include "math_api.h"
#include "ext_hello.h"

#ifdef PRIVATE_DETAIL_SECRET
#error "VisibilityClosure violation: PRIVATE_DETAIL_SECRET leaked across private edge!"
#endif

#ifndef ROOT_FLAG
#error "Workspace inheritance failure: ROOT_FLAG missing!"
#endif

#ifndef MATH_API_VER
#error "Public transitive define failure: MATH_API_VER missing!"
#endif

int main() {
  // math_compute(5) = 5 + 11 + 42 + 7 = 65; wrap_run(5) = 130; + ext_hello_offset() = 1130
  int val = wrap_run(5) + ext_hello_offset();
  std::printf("AC145_146_RESULT=%d ROOT=%d MATH=%d\\n", val, ROOT_FLAG, MATH_API_VER);
  return 0;
}
""")


def setup_negative_workspaces(neg_root: Path):
    # 1. Cycle workspace: a -> b -> a
    cyc = neg_root / "cycle-ws"
    write_text(cyc / "workspace.yaml", """schema: 2
workspace: "cyc-root"
members: ["a"]
""")
    write_text(cyc / "a" / "workspace.yaml", """schema: 2
workspace: "a"
members: ["../b"]
""")
    write_text(cyc / "b" / "workspace.yaml", """schema: 2
workspace: "b"
members: ["../a"]
""")

    # 2. Invalid member workspace
    bad = neg_root / "bad-member-ws"
    write_text(bad / "workspace.yaml", """schema: 2
workspace: "bad-root"
members: ["does/not/exist"]
""")

    # 3. Duplicate target ID workspace
    dup = neg_root / "dup-target-ws"
    write_text(dup / "workspace.yaml", """schema: 2
workspace: "dup-root"
targets:
  - name: "same"
    kind: "static_lib"
    sources: ["a.c"]
  - name: "same"
    kind: "static_lib"
    sources: ["b.c"]
""")
    write_text(dup / "a.c", "int fa(void) { return 1; }\n")
    write_text(dup / "b.c", "int fb(void) { return 2; }\n")


def main():
    print("=== AC-145 & AC-146 Live E2E Acceptance Suite ===")
    if TEST_ROOT_WIN.exists():
        shutil.rmtree(TEST_ROOT_WIN)
    TEST_ROOT_WIN.mkdir(parents=True, exist_ok=True)

    overlay_win = TEST_ROOT_WIN / "overlay"
    ws_win = TEST_ROOT_WIN / "root-ws"
    neg_win = TEST_ROOT_WIN / "negative"
    setup_overlay_port(overlay_win)
    setup_nested_workspace(ws_win)
    setup_negative_workspaces(neg_win)

    store_src_ninja = f"{TEST_ROOT_WSL}/store-ninja-source"
    store_ws = f"{TEST_ROOT_WSL}/store-ws"
    ports_arg = f"{REPO_WSL}:{TEST_ROOT_WSL}/overlay"

    # ------------------------------------------------------------------
    # TEST 1: Real source build of all 16 functional atoms of Ninja 1.12.1
    # ------------------------------------------------------------------
    print("\n[1] Real source install of 16-atom ports/ninja--ninja-build[mode=source] (offline cache)")
    t0 = time.time()
    rc, out = run_wsl(f"""set -e
mkdir -p "{store_src_ninja}/cache"
cp -f "{CACHE_WSL}/ninja-1.12.1-v1.12.1" "{store_src_ninja}/cache/sha256-821bdff48a3f683bc4bb3b6f0b5fe7b2d647cf65d52aeb63328c91a6c6df285a-v1.12.1"
"{GCPKG_WSL}" install --offline --no-trace --ports "{REPO_WSL}" --store "{store_src_ninja}" "ports/ninja--ninja-build[mode=source]"
NINJA_BIN=$(find "{store_src_ninja}/pkg" -path "*/ports__ninja--ninja-build__cli-*" -name ninja -type f | head -n 1)
echo "NINJA_BIN=$NINJA_BIN"
"$NINJA_BIN" --version
"{GCPKG_WSL}" verify --full --store "{store_src_ninja}"
""", timeout=300)
    dt = time.time() - t0
    check(rc == 0, f"ports/ninja--ninja-build[mode=source] 16-atom real build & verify ({dt:.1f}s)", out)
    check("1.12.1" in out, "source-built ninja --version reports 1.12.1", out)

    # ------------------------------------------------------------------
    # TEST 2: Real install of plugins/workspace + plugins/systems/ninja + ports/ext-hello
    # ------------------------------------------------------------------
    print("\n[2] Real install of plugins/workspace (pulls plugins/systems/ninja + ports/ninja--ninja-build)")
    t0 = time.time()
    rc, out = run_wsl(f"""
mkdir -p "{store_ws}"
"{GCPKG_WSL}" install --ports "{ports_arg}" --store "{store_ws}" plugins/workspace
""", timeout=240)
    dt = time.time() - t0
    check(rc == 0, f"plugins/workspace real install into clean Store ({dt:.1f}s)", out)

    # ------------------------------------------------------------------
    # TEST 3: Phase 1 `gcpkg configure` (ZERO compilation + build.ninja + compdb + VisibilityClosure)
    # ------------------------------------------------------------------
    print("\n[3] Phase 1: gcpkg configure on 3-level nested workspace (ZERO compilation!)")
    rc, out = run_wsl(f"""
cd "{TEST_ROOT_WSL}"
"{GCPKG_WSL}" configure "{TEST_ROOT_WSL}/root-ws" --ports "{ports_arg}" --store "{store_ws}"
""", timeout=180)
    check(rc == 0, "gcpkg configure exited 0 on 3-level nested workspace", out)

    build_dir_win = ws_win / ".gcpkg" / "build"
    build_ninja = build_dir_win / "build.ninja"
    compdb_root = ws_win / "compile_commands.json"
    compdb_build = build_dir_win / "compile_commands.json"
    clangd_file = ws_win / ".clangd"
    graph_file = build_dir_win / "gcpkg-graph.json"

    check(build_ninja.is_file(), "Phase 1 generated <build_dir>/build.ninja")
    check(compdb_root.is_file(), "Phase 1 generated <root>/compile_commands.json upfront")
    check(compdb_build.is_file(), "Phase 1 generated <build_dir>/compile_commands.json")
    check(clangd_file.is_file(), "Phase 1 generated <root>/.clangd")
    check(graph_file.is_file(), "Phase 1 generated <build_dir>/gcpkg-graph.json")

    # Verify ZERO compiled binaries/objects exist after Phase 1!
    compiled_artifacts = [
        str(p) for p in build_dir_win.rglob("*")
        if p.is_file() and (p.suffix in (".o", ".a", ".so") or p.name == "cli")
    ]
    check(len(compiled_artifacts) == 0, "Phase 1 performed ZERO compilation (0 .o/.a/.so/exe)", str(compiled_artifacts))

    # Inspect compile_commands.json for all 4 TUs + VisibilityClosure!
    if compdb_root.is_file():
        cdb = json.loads(compdb_root.read_text(encoding="utf-8"))
        by_file = {os.path.basename(e["file"]): e for e in cdb if isinstance(e, dict) and "file" in e}
        check(
            {"detail.c", "math.c", "wrap.c", "main.cpp"}.issubset(set(by_file.keys())),
            "compile_commands.json contains all 4 nested workspace TUs upfront",
            f"keys={sorted(by_file.keys())}",
        )
        main_entry = by_file.get("main.cpp", {})
        main_cmd = main_entry.get("command") or " ".join(str(x) for x in (main_entry.get("arguments") or []))
        check("-DROOT_FLAG=7" in main_cmd, "main.cpp inherits root workspace define ROOT_FLAG=7", main_cmd)
        check("-DMATH_API_VER=42" in main_cmd, "main.cpp receives transitive public define MATH_API_VER=42", main_cmd)
        check("PRIVATE_DETAIL_SECRET" not in main_cmd, "VisibilityClosure blocks PRIVATE_DETAIL_SECRET from main.cpp", main_cmd)
        check("libs/core/detail/include" not in main_cmd, "VisibilityClosure blocks private detail/include from main.cpp", main_cmd)
        check("ext-hello" in main_cmd or "ports__ext-hello" in main_cmd, "main.cpp receives external Store port ext-hello include dir", main_cmd)

    # ------------------------------------------------------------------
    # TEST 4: Phase 2A — Standalone `ninja -C <build_dir>` directly
    # ------------------------------------------------------------------
    print("\n[4] Phase 2A: Standalone ninja -C <build_dir> directly (self-contained build.ninja)")
    rc, out = run_wsl(f"""set -e
NINJA_BIN=$(find "{store_src_ninja}/pkg" -path "*/ports__ninja--ninja-build__cli-*" -name ninja -type f | head -n 1)
"$NINJA_BIN" -C "{TEST_ROOT_WSL}/root-ws/.gcpkg/build"
LD_LIBRARY_PATH="{TEST_ROOT_WSL}/root-ws/.gcpkg/build/lib" "{TEST_ROOT_WSL}/root-ws/.gcpkg/build/bin/cli"
""", timeout=180)
    check(rc == 0, "Standalone ninja -C <build_dir> compiled & linked all 4 targets", out)
    check("AC145_146_RESULT=1130 ROOT=7 MATH=42" in out, "Standalone-built cli produced exact expected output (1130)", out)

    # ------------------------------------------------------------------
    # TEST 5: Phase 2B — Clean + `gcpkg build` + 1-TU Incremental Rebuild
    # ------------------------------------------------------------------
    print("\n[5] Phase 2B: gcpkg build + 1-TU incremental rebuild proof")
    rc, out = run_wsl(f"""set -e
cd "{TEST_ROOT_WSL}"
rm -rf "{TEST_ROOT_WSL}/root-ws/.gcpkg/build/obj" "{TEST_ROOT_WSL}/root-ws/.gcpkg/build/lib" "{TEST_ROOT_WSL}/root-ws/.gcpkg/build/bin"
"{GCPKG_WSL}" build "{TEST_ROOT_WSL}/root-ws" --ports "{ports_arg}" --store "{store_ws}"
LD_LIBRARY_PATH="{TEST_ROOT_WSL}/root-ws/.gcpkg/build/lib" "{TEST_ROOT_WSL}/root-ws/.gcpkg/build/bin/cli"
""", timeout=180)
    check(rc == 0, "gcpkg build exited 0 from configured build.ninja", out)
    check("AC145_146_RESULT=1130 ROOT=7 MATH=42" in out, "gcpkg build produced working cli executable (1130)", out)

    # Touch ONLY main.cpp (+2s) and verify incremental rebuild compiles ONLY main.cpp!
    rc, out = run_wsl(f"""
cd "{TEST_ROOT_WSL}"
sleep 1
touch "{TEST_ROOT_WSL}/root-ws/apps/cli/src/main.cpp"
"{GCPKG_WSL}" build "{TEST_ROOT_WSL}/root-ws" --ports "{ports_arg}" --store "{store_ws}"
""", timeout=180)
    check(rc == 0, "Incremental gcpkg build after touching main.cpp exited 0", out)
    check("main.cpp" in out or "CXX" in out or "LINK" in out, "Incremental rebuild triggered main.cpp compile/link", out)
    check("detail.c" not in out and "math.c" not in out and "wrap.c" not in out, "Incremental rebuild did NOT recompile untouched detail/math/wrap", out)

    # ------------------------------------------------------------------
    # TEST 6: Full `install` Capability (--prefix AND isomorphic --to-store)
    # ------------------------------------------------------------------
    print("\n[6] Preserved install capability: --prefix AND isomorphic --to-store + verify --full")
    prefix_wsl = f"{TEST_ROOT_WSL}/installed-prefix"
    rc, out = run_wsl(f"""set -e
cd "{TEST_ROOT_WSL}"
"{GCPKG_WSL}" workspace install "{TEST_ROOT_WSL}/root-ws" --prefix "{prefix_wsl}" --ports "{ports_arg}" --store "{store_ws}"
LD_LIBRARY_PATH="{prefix_wsl}/lib" "{prefix_wsl}/bin/cli"
""", timeout=180)
    check(rc == 0, "gcpkg workspace install --prefix exited 0", out)
    check("AC145_146_RESULT=1130 ROOT=7 MATH=42" in out, "Installed prefix bin/cli runs cleanly (1130)", out)
    prefix_win = TEST_ROOT_WIN / "installed-prefix"
    check((prefix_win / "include" / "wrap.h").is_file() and (prefix_win / "include" / "math_api.h").is_file(),
          "Installed prefix contains exported headers (wrap.h, math_api.h)")
    check((prefix_win / "lib" / "libwrap.so").is_file() and (prefix_win / "lib" / "libmath.a").is_file(),
          "Installed prefix contains installed libraries (libwrap.so, libmath.a)")

    rc, out = run_wsl(f"""set -e
cd "{TEST_ROOT_WSL}"
"{GCPKG_WSL}" workspace install "{TEST_ROOT_WSL}/root-ws" --to-store --ports "{ports_arg}" --store "{store_ws}"
"{GCPKG_WSL}" verify --full --store "{store_ws}"
""", timeout=180)
    check(rc == 0, "gcpkg workspace install --to-store committed & gcpkg verify --full PASSED", out)
    check("workspaces/root-ws" in out or "workspaces__root-ws" in out, "Workspace committed as immutable Store artifact", out)

    # ------------------------------------------------------------------
    # TEST 7: Recursive workspace tree & status
    # ------------------------------------------------------------------
    print("\n[7] Recursive workspace tree & status")
    rc, out = run_wsl(f"""set -e
cd "{TEST_ROOT_WSL}/root-ws"
"{GCPKG_WSL}" workspace tree --ports "{ports_arg}" --store "{store_ws}"
"{GCPKG_WSL}" workspace status --ports "{ports_arg}" --store "{store_ws}"
""", timeout=120)
    check(rc == 0, "gcpkg workspace tree & status exited 0", out)
    check("libs/core/detail" in out and "libs/core/math" in out and "apps/cli" in out,
          "workspace tree displays all 3 nested levels", out)

    # ------------------------------------------------------------------
    # TEST 8: Adversarial Negative Tests (anti-rubber-stamp)
    # ------------------------------------------------------------------
    print("\n[8] Adversarial negative tests (E_WORKSPACE_CYCLE, E_WORKSPACE_INVALID_MEMBER, E_WORKSPACE_DUPLICATE_TARGET, E_GENERATOR_NOT_INSTALLED)")
    neg_cases = [
        ("cycle-ws", "E_WORKSPACE_CYCLE", ""),
        ("bad-member-ws", "E_WORKSPACE_INVALID_MEMBER", ""),
        ("dup-target-ws", "E_WORKSPACE_DUPLICATE_TARGET", ""),
    ]
    for folder, expected_err, extra in neg_cases:
        rc, out = run_wsl(f"""
cd "{TEST_ROOT_WSL}"
"{GCPKG_WSL}" configure "{TEST_ROOT_WSL}/negative/{folder}" {extra} --ports "{ports_arg}" --store "{store_ws}"
""", timeout=120)
        check(rc != 0 and expected_err in out, f"Negative test {folder} fails with {expected_err}", out)

    rc, out = run_wsl(f"""
cd "{TEST_ROOT_WSL}"
"{GCPKG_WSL}" configure "{TEST_ROOT_WSL}/root-ws" --generator=bogus-nonexistent --ports "{ports_arg}" --store "{store_ws}"
""", timeout=120)
    check(rc != 0 and "E_GENERATOR_NOT_INSTALLED" in out, "Negative test --generator=bogus-nonexistent fails with E_GENERATOR_NOT_INSTALLED", out)

    print(f"\n=== AC-145/146 SUMMARY: {passed} passed, {failed} failed ===")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
