#!/usr/bin/env python3
"""AC-001 Permanent Live C++20 Microkernel Purity Verification Suite.

Verifies Red Line 1 / Boundary #75 / Phase 1.1 against the real compiled C++20 binary:
  1. Static probe (`tests/probes/probe_ac001.py`) exits 0 (0 anomalies).
  2. `ldd` & `readelf -d` (DT_NEEDED) on compiled `gcpkg`: links ONLY liblua5.4 + libyaml-cpp
     + standard C/C++/POSIX runtime; ZERO libcurl / libarchive / libssl / libcrypto / domain libs.
  3. Binary symbol scan (`nm`): ZERO BuiltinIO / parallel_download / l_compiler / l_wrapper_bin /
     curl_easy_ / archive_read_ / InterceptMain symbols.
  4. Live runtime verification via compiled `gcpkg`:
     - Removed primitives are strictly nil (`parallel_download`, `compiler`, `wrapper_bin`,
       `builtin_download`, `builtin_extract`).
     - `sys.walk_files(symlink_dir .. "/")` refuses trailing-slash symlink dereference & returns array.
     - Full-path executable allowlist blocks `env -S` & `env -u FOO <unregistered>` with SIGABRT.
"""
from __future__ import annotations

import pathlib
import re
import subprocess
import sys

REPO = pathlib.Path(__file__).resolve().parents[1]
WSL_REPO = "/mnt/f/SoftwareDevelop/gcpkg/gcpkg-cnb"
WSL_BIN = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg"

BANNED_NEEDED_LIBS = (
    "libcurl", "libarchive", "libssl", "libcrypto",
    "libssh2", "libnghttp2", "libgit2", "libsqlite",
    "libxml2", "libexpat", "libbz2", "liblzma", "libzstd",
)

BANNED_SYMBOLS = (
    "BuiltinIO", "parallel_download", "l_compiler", "l_wrapper_bin",
    "builtin_download", "builtin_extract", "curl_easy_", "archive_read_",
    "InterceptMain", "EVP_Digest", "SHA256_Init",
)


def run_wsl(script: str, timeout: int = 120) -> subprocess.CompletedProcess:
    proc = subprocess.run(
        ["wsl", "bash", "-s"],
        input=script.replace("\r\n", "\n").encode("utf-8"),
        capture_output=True,
        timeout=timeout,
    )
    return subprocess.CompletedProcess(
        proc.args,
        proc.returncode,
        proc.stdout.decode("utf-8", errors="replace"),
        proc.stderr.decode("utf-8", errors="replace"),
    )


def main() -> int:
    passed = 0
    failed = 0

    def check(name: str, ok: bool, detail: str = "") -> None:
        nonlocal passed, failed
        if ok:
            passed += 1
            print(f"[PASS] {name}" + (f" ({detail})" if detail else ""))
        else:
            failed += 1
            print(f"[FAIL] {name}" + (f": {detail}" if detail else ""))

    # 1. Dedicated static probe
    r_probe = subprocess.run(
        [sys.executable, str(REPO / "tests" / "probes" / "probe_ac001.py")],
        capture_output=True, text=True, timeout=60,
    )
    check("T1_probe_ac001_zero_anomalies", r_probe.returncode == 0,
          r_probe.stdout.strip().splitlines()[-1] if r_probe.stdout.strip() else r_probe.stderr.strip())

    # 2. Live binary existence + ldd + readelf DT_NEEDED
    r_ldd = run_wsl(f"""set -euo pipefail
test -x "{WSL_BIN}"
echo "=== LDD ==="
ldd "{WSL_BIN}"
echo "=== NEEDED ==="
readelf -d "{WSL_BIN}" | grep NEEDED || true
echo "=== NM_CHECK ==="
nm -C "{WSL_BIN}" 2>/dev/null | grep -E "BuiltinIO|parallel_download|l_compiler|l_wrapper_bin|builtin_download|builtin_extract|curl_easy_|archive_read_|InterceptMain|EVP_Digest|SHA256_Init" || true
""")
    check("T2_binary_exists_and_inspectable", r_ldd.returncode == 0, r_ldd.stderr.strip())
    out = r_ldd.stdout
    ldd_sec = out.split("=== LDD ===")[-1].split("=== NEEDED ===")[0] if "=== LDD ===" in out else ""
    needed_sec = out.split("=== NEEDED ===")[-1].split("=== NM_CHECK ===")[0] if "=== NEEDED ===" in out else ""
    nm_sec = out.split("=== NM_CHECK ===")[-1].strip() if "=== NM_CHECK ===" in out else ""

    check("T3_dt_needed_has_lua54", "liblua5.4" in needed_sec, "liblua5.4 in DT_NEEDED")
    check("T4_dt_needed_has_yaml_cpp", "libyaml-cpp" in needed_sec, "libyaml-cpp in DT_NEEDED")

    found_banned_ldd = [lib for lib in BANNED_NEEDED_LIBS if re.search(rf"\b{re.escape(lib)}", ldd_sec, re.I)]
    found_banned_needed = [lib for lib in BANNED_NEEDED_LIBS if re.search(rf"\b{re.escape(lib)}", needed_sec, re.I)]
    check("T5_ldd_zero_banned_libs", r_ldd.returncode == 0 and bool(ldd_sec.strip()) and len(found_banned_ldd) == 0,
          f"banned={found_banned_ldd}" if found_banned_ldd else "0 banned libs in ldd")
    check("T6_dt_needed_zero_banned_libs", r_ldd.returncode == 0 and bool(needed_sec.strip()) and len(found_banned_needed) == 0,
          f"banned={found_banned_needed}" if found_banned_needed else "0 banned libs in DT_NEEDED")

    nm_lines = [l for l in nm_sec.splitlines() if l.strip()]
    check("T7_nm_zero_banned_symbols", r_ldd.returncode == 0 and len(nm_lines) == 0,
          f"hits={nm_lines[:5]}" if nm_lines else "0 banned symbols in binary")

    # 3. Live Lua microkernel runtime checks (removed primitives + walk_files trailing-slash + env -S/-u allowlist)
    r_live = run_wsl(f"""set -euo pipefail
mkdir -p /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests
WORK=$(mktemp -d /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac001_XXXXXX)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/ext_secret" "$WORK/box"
echo "TOP_SECRET" > "$WORK/ext_secret/secret.txt"
ln -s "$WORK/ext_secret" "$WORK/box/linkdir"

# Run driver via custom lua/main.lua shim so we exercise gcpkg.sys directly inside the compiled binary
mkdir -p "$WORK/share/lua"
cp -r "{WSL_REPO}/lua/gcpkg" "$WORK/share/lua/"
cat > "$WORK/share/lua/main.lua" << 'LUA'
local M = {{}}
function M.run(args)
    local mode = args[1] or "purity"
    local sys = gcpkg.sys
    if mode == "purity" then
        local banned = {{ "parallel_download", "compiler", "wrapper_bin", "builtin_download", "builtin_extract" }}
        for _, k in ipairs(banned) do
            assert(sys[k] == nil, "banned sys primitive still present: " .. k)
        end
        local linkDir = os.getenv("AC001_LINKDIR")
        local wf1 = sys.walk_files(linkDir)
        local wf2 = sys.walk_files(linkDir .. "/")
        assert(#wf1 == 0, "walk_files followed symlink dir")
        assert(#wf2 == 0, "walk_files followed trailing-slash symlink dir")
        assert(sys.json_encode(wf2) == "[]", "walk_files empty result not JSON array")
        assert(sys.is_exec_allowlist_enforced() == true, "allowlist not enforced")
        print("LIVE_PURITY_OK")
        return 0
    elseif mode == "env_split" then
        sys.register_allowed_exec("/usr/bin/env", "system", "test")
        sys.capture({{ cmd = {{ "/usr/bin/env", "-S", "/bin/echo pwn" }}, clean_env = true }})
        return 0
    elseif mode == "env_unset_bypass" then
        sys.register_allowed_exec("/usr/bin/env", "system", "test")
        sys.capture({{ cmd = {{ "/usr/bin/env", "-u", "FOO", "/bin/ls" }}, clean_env = true }})
        return 0
    end
    return 1
end
return M
LUA

AC001_LINKDIR="$WORK/box/linkdir" GCPKG_SHARE="$WORK/share" "{WSL_BIN}" purity

set +e
OUT_S=$(GCPKG_SHARE="$WORK/share" "{WSL_BIN}" env_split 2>&1)
RC_S=$?
OUT_U=$(GCPKG_SHARE="$WORK/share" "{WSL_BIN}" env_unset_bypass 2>&1)
RC_U=$?
set -e
echo "RC_S=$RC_S"
echo "$OUT_S"
echo "RC_U=$RC_U"
echo "$OUT_U"
""")
    check("T8_live_purity_and_walk_files_symlink_safe",
          "LIVE_PURITY_OK" in r_live.stdout,
          r_live.stdout.strip()[:200] + " | " + r_live.stderr.strip()[:200])
    check("T9_env_split_string_hard_aborted",
          "FATAL [E_UNREGISTERED_EXECUTABLE]" in r_live.stdout and "env -S" in r_live.stdout and "RC_S=0" not in r_live.stdout,
          "env -S rejected with SIGABRT")
    check("T10_env_unset_wrapper_bypass_hard_aborted",
          "RC_U=0" not in r_live.stdout and "/bin/ls" in r_live.stdout and "FATAL [E_UNREGISTERED_EXECUTABLE]" in r_live.stdout,
          "env -u FOO /bin/ls rejected with SIGABRT")

    print(f"\nSUMMARY: {passed} passed, {failed} failed")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
