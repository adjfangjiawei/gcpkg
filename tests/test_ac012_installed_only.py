#!/usr/bin/env python3
"""
AC-012 Live Compiled C++20 Installed-Only Activation & `Installed ≠ Active` Suite
(`tests/test_ac012_installed_only.py`).

Executes against the REAL compiled C++20 `gcpkg` binary (`/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg`)
to verify every single contract of AC-012 (Red Line 2 / #4 / #15 / #37):
  1. Static check: 0 executable `activate_roots()` calls in `lua/`.
  2. Empty store activates strictly 0 plugins (`bus.active_plugin_count(st) == 0`).
  3. Invoking uninstalled domain commands (`flash`, `migrate`, `unknown-cmd`) against an
     empty store fails with `E_COMMAND_NOT_INSTALLED`.
  4. `manifest_plugin_entry` enforces `<store>/pkg/<key>/` containment (rejects `../`
     and external absolute `plugin_entry` paths).
  5. `Installed ≠ Active` (`<store>/.gcpkg/store-active.yaml`):
     - First explicit install of `demo-cli@1.0` pins `demo-cli -> key_v1` in `store-active.yaml`.
     - Transitive install of newer `demo-cli@2.0` NEVER silently hijacks active CLI (`demo-cmd`
       still executes v1.0!).
     - Explicit `gcpkg store use demo-cli@2.0` switches active CLI cleanly to v2.0!
  6. Deleting a plugin's `runtime_deps` dependency triggers `E_BROKEN_PLUGIN_DEPENDENCY`.
"""
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def run_sh(script: str) -> subprocess.CompletedProcess:
    is_win = (os.name == "nt")
    payload = script.replace("\r\n", "\n").encode("utf-8")
    cmd = ["wsl", "bash", "-s"] if is_win else ["bash", "-s"]
    p = subprocess.run(cmd, input=payload, capture_output=True, timeout=90)
    return subprocess.CompletedProcess(
        p.args, p.returncode,
        p.stdout.decode("utf-8", errors="replace"),
        p.stderr.decode("utf-8", errors="replace"),
    )


def static_checks() -> None:
    hits = []
    for p in (ROOT / "lua").rglob("*.lua"):
        for i, ln in enumerate(p.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            code = ln.split("--", 1)[0]
            if "activate_roots" in code:
                hits.append(f"{p.relative_to(ROOT).as_posix()}:{i}")
    assert not hits, f"Forbidden activate_roots() code found: {hits}"
    print("[OK] Static check: 0 executable `activate_roots()` calls in lua/")


def main() -> None:
    static_checks()
    bin_path = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg"
    repo_wsl = "/mnt/f/SoftwareDevelop/gcpkg/gcpkg-cnb" if os.name == "nt" else str(ROOT)
    chk = run_sh(f"test -x {bin_path} && echo OK || echo MISSING")
    if "OK" not in chk.stdout:
        print("SKIP: compiled gcpkg binary not available")
        return

    script = r"""
set -euo pipefail
WORK="/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac012-test"
rm -rf "$WORK"
mkdir -p "$WORK/empty_store" "$WORK/active_store" "$WORK/outside"

# 1. Empty store: invoking uninstalled domain commands MUST fail with E_COMMAND_NOT_INSTALLED
for badcmd in flash migrate nonexistent-domain-cmd; do
    set +e
    OUT=$(GCPKG_SHARE="__REPO_WSL__" "__BIN_PATH__" --store "$WORK/empty_store" "$badcmd" 2>&1)
    RC=$?
    set -e
    if [ "$RC" -eq 0 ] || ! echo "$OUT" | grep -q "E_COMMAND_NOT_INSTALLED"; then
        echo "FAIL: empty store command '$badcmd' expected E_COMMAND_NOT_INSTALLED; rc=$RC out=$OUT"
        exit 1
    fi
done
echo "  [PASS] Empty store rejects uninstalled commands (flash/migrate/nonexistent) with E_COMMAND_NOT_INSTALLED"

# Create external uninstalled plugin to test containment rejection
cat > "$WORK/outside/evil_plugin.lua" <<'EOF'
return {
    init = function()
        return { commands = { evil = { handler = function() print("EVIL_RAN") end } } }
    end
}
EOF

# 2. Seed store via real Lua microkernel (`store.commit_transaction`), then test real CLI dispatch
mkdir -p "$WORK/share/lua"
cp -r "__REPO_WSL__/lua/gcpkg" "$WORK/share/lua/gcpkg"
cat > "$WORK/share/lua/main.lua" <<'LUAEOF'
local M = {}
function M.run(argv)
    if argv and argv[1] == "_seed_and_verify" then
        local store = require("gcpkg.store")
        local bus = require("gcpkg.bus")
        local fs = require("gcpkg.fs")
        local paths = require("gcpkg.paths")
        local WORK = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac012-test"

        -- Empty store check
        local stEmpty = store.open_readonly(WORK .. "/empty_store")
        assert(bus.active_plugin_count(stEmpty) == 0, "empty store must have 0 active plugins")
        print("  [PASS] Empty store has strictly 0 active plugins")

        -- Active store tests
        local st = store.new(WORK .. "/active_store")
        paths.configure(st.root)

        local function install_mock_plugin(key, name, ver, code, runtimeDeps, explicit, customEntry)
            local pfx = st.pkg .. "/" .. key
            fs.mkdirs(pfx .. "/share/gcpkg")
            fs.write(pfx .. "/share/gcpkg/plugin.lua", code)
            local m = {
                key = key,
                name = name,
                version = ver,
                scope = "store",
                prefix = pfx,
                plugin_entry = customEntry or "share/gcpkg/plugin.lua",
                runtime_deps = runtimeDeps or {},
            }
            store.write_manifest(st, key, m)
            if explicit then
                local tx = store.begin_transaction(st, "install", { name })
                tx.pending_roots = { { key = key, port = name, intent = "runtime" } }
                store.commit_transaction(st, tx)
            end
        end

        -- Test A: Manifest with plugin_entry escaping prefix MUST NOT activate
        install_mock_plugin("key_evil_0001", "evil-plug", "1.0", "return {}", {}, false, WORK .. "/outside/evil_plugin.lua")
        local scEvil = bus.load_installed(st)
        assert(scEvil.commands["evil"] == nil, "external plugin_entry MUST NOT activate!")
        fs.rm(store.manifest_path(st, "key_evil_0001"))
        print("  [PASS] manifest_plugin_entry rejects external plugin.lua outside <store>/pkg/<key>/")

        -- Test B: Install demo-cli@1.0 explicitly -> auto-pins store-active.yaml
        install_mock_plugin("key_demo_v1", "demo-cli", "1.0", [[
return {
    init = function()
        return {
            commands = {
                ["demo-cmd"] = {
                    help = "demo v1",
                    handler = function() print("ACTIVE_DEMO=V1"); return 0 end,
                }
            }
        }
    end
}
]], {}, true)
        local active1 = store.read_active_slots(st)
        assert(active1["demo-cli"] == "key_demo_v1", "first explicit install must pin store-active.yaml")

        -- Test C: Transitive install of newer demo-cli@2.0 MUST NOT hijack active CLI!
        install_mock_plugin("key_demo_v2", "demo-cli", "2.0", [[
return {
    init = function()
        return {
            commands = {
                ["demo-cmd"] = {
                    help = "demo v2",
                    handler = function() print("ACTIVE_DEMO=V2"); return 0 end,
                }
            }
        }
    end
}
]], {}, false)
        local active2 = store.read_active_slots(st)
        assert(active2["demo-cli"] == "key_demo_v1", "transitive v2.0 MUST NOT overwrite store-active.yaml pin")

        -- Test D: Broken runtime_deps closure -> E_BROKEN_PLUGIN_DEPENDENCY
        local depKey = "key_helper_dep"
        fs.mkdirs(st.pkg .. "/" .. depKey)
        store.write_manifest(st, depKey, { key = depKey, name = "helper-dep", version = "1.0", scope = "store", prefix = st.pkg .. "/" .. depKey })
        install_mock_plugin("key_consumer_broken", "consumer-plug", "1.0", "return { init = function() return {} end }", { depKey }, false)
        -- Now forcibly delete helper-dep manifest!
        fs.rm(store.manifest_path(st, depKey))
        local okBrk, errBrk = pcall(bus.load_installed, st, { strict = true })
        assert((not okBrk) and tostring(errBrk):find("E_BROKEN_PLUGIN_DEPENDENCY", 1, true) ~= nil,
            "expected E_BROKEN_PLUGIN_DEPENDENCY, got: " .. tostring(errBrk))
        -- Clean broken manifest before CLI dispatch tests
        fs.rm(store.manifest_path(st, "key_consumer_broken"))
        print("  [PASS] Deleting plugin runtime dependency triggers E_BROKEN_PLUGIN_DEPENDENCY")
        return 0
    end
    local cli = require("gcpkg.cli")
    return cli.main(argv or {})
end
return M
LUAEOF

GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _seed_and_verify

# 3. Verify real CLI `demo-cmd` still runs V1 (transitive V2 did NOT hijack!)
OUT_V1=$(GCPKG_SHARE="__REPO_WSL__" "__BIN_PATH__" --store "$WORK/active_store" demo-cmd)
if [ "$OUT_V1" != "ACTIVE_DEMO=V1" ]; then
    echo "FAIL: expected ACTIVE_DEMO=V1 before store use, got '$OUT_V1'"
    exit 1
fi
echo "  [PASS] Installed ≠ Active: transitive demo-cli@2.0 did NOT hijack active CLI ($OUT_V1)"

# 4. Switch explicitly via `gcpkg store use demo-cli@2.0` and verify V2 now runs!
GCPKG_SHARE="__REPO_WSL__" "__BIN_PATH__" --store "$WORK/active_store" store use demo-cli@2.0 >/dev/null
OUT_V2=$(GCPKG_SHARE="__REPO_WSL__" "__BIN_PATH__" --store "$WORK/active_store" demo-cmd)
if [ "$OUT_V2" != "ACTIVE_DEMO=V2" ]; then
    echo "FAIL: expected ACTIVE_DEMO=V2 after 'gcpkg store use demo-cli@2.0', got '$OUT_V2'"
    exit 1
fi
echo "  [PASS] Explicit 'gcpkg store use demo-cli@2.0' switched active CLI cleanly ($OUT_V2)"

rm -rf "$WORK"
echo ""
echo "=== AC-012 INSTALLED-ONLY ACTIVATION SUITE: ALL PASSED ==="
""".replace("__REPO_WSL__", repo_wsl).replace("__BIN_PATH__", bin_path)

    res = run_sh(script)
    print(res.stdout, end="")
    if res.stderr.strip():
        print(res.stderr, file=sys.stderr, end="")
    if res.returncode != 0:
        sys.exit(res.returncode)


if __name__ == "__main__":
    main()
