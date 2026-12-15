#!/usr/bin/env python3
"""Run a Lua acceptance test file inside the real C++20 `gcpkg` Lua 5.4 VM (zero mocks)."""
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

REPO = Path("/mnt/f/SoftwareDevelop/gcpkg/gcpkg-cnb")
GCPKG = Path("/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg")


def main():
    if len(sys.argv) < 2:
        print("usage: run_lua_in_gcpkg.py <test_script.lua>", file=sys.stderr)
        sys.exit(2)
    test_path = Path(sys.argv[1]).resolve()
    tag = f"harness_{int(time.time())}_{os.getpid()}"
    h = Path("/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest") / tag
    home = Path("/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest") / f"{tag}_home"
    (h / "lua" / "gcpkg").mkdir(parents=True, exist_ok=True)
    (h / "gcpkg").mkdir(parents=True, exist_ok=True)
    home.mkdir(parents=True, exist_ok=True)
    for src in (REPO / "lua" / "gcpkg").glob("*.lua"):
        if src.name != "cli.lua":
            shutil.copy2(src, h / "gcpkg" / src.name)
            shutil.copy2(src, h / "lua" / "gcpkg" / src.name)
    shim = (
        f'return {{\n'
        f'    main = function()\n'
        f'        _G.__GCPKG_REPO_ROOT = "{REPO}"\n'
        f'        gcpkg.sys.loadchunk_env("{test_path}", _ENV)\n'
        f'        return 0\n'
        f'    end\n'
        f'}}\n'
    )
    (h / "lua" / "gcpkg" / "cli.lua").write_text(shim, encoding="utf-8")
    (h / "gcpkg" / "cli.lua").write_text(shim, encoding="utf-8")
    env = os.environ.copy()
    env["GCPKG_SHARE"] = str(h)
    env["GCPKG_LUA_PATH"] = str(h)
    env["GCPKG_HOME"] = str(home)
    try:
        r = subprocess.run([str(GCPKG)], env=env, cwd=str(h))
        sys.exit(r.returncode)
    finally:
        shutil.rmtree(h, ignore_errors=True)
        shutil.rmtree(home, ignore_errors=True)


if __name__ == "__main__":
    main()
