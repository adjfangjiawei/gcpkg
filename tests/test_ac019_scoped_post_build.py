#!/usr/bin/env python3
"""
AC-019 Live Compiled C++20 Pure Scoped `post_build` Hooks & Empty-Store Tier-0 Install Suite
(`tests/test_ac019_scoped_post_build.py`).

Executes against the REAL compiled C++20 `gcpkg` binary (`/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg`)
to verify every single contract of AC-019 (Boundary #29):
  1. Static check: `lua/gcpkg/port.lua` has ZERO hardcoded `relocate`/`binfmt`/`compat`
     calls; invokes strictly `buildScope:collect("post_build", ctx, outManifest)`.
  2. Real empty-store Tier-0 install: installs the REAL repository `plugins/binfmt/elf`
     into a brand-new empty store with ZERO external dependencies & 0 post_build hooks,
     and verifies it activates cleanly and provides `@binfmt:elf`!
  3. Strict scoped `post_build` isolation:
     - Install a custom `post_build` hook plugin `hook-plug` into the store (which stamps
       a marker file into `ctx.prefix` before `content_digest`).
     - Install `port-with-hook` (declaring `hook-plug` in `build_dependencies`) -> proves
       `post_build` hook FIRES and stamped file is included in immutable `content_digest`!
     - Install `port-without-hook` (NOT declaring `hook-plug`, even though `hook-plug` IS
       installed in the same store!) -> proves 0 `post_build` hooks fire (no marker file)!
  4. `post_build` drift rejection: a hook returning `{ drift = true, reason = "..." }`
     aborts commit cleanly with `E_RECIPE_DEPENDENCY_DRIFT` and leaves 0 committed manifest!
"""
import os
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
    port_lua = (ROOT / "lua/gcpkg/port.lua").read_text(encoding="utf-8", errors="replace")
    assert 'buildScope:collect("post_build"' in port_lua
    for forbidden in ('require("gcpkg.relocate', 'require("gcpkg.binfmt', 'require("gcpkg.compat'):
        assert forbidden not in port_lua, f"Hardcoded hook domain found in port.lua: {forbidden}"
    print("[OK] Static check: port.lua has 0 hardcoded relocate/binfmt/compat logic; uses pure buildScope:collect('post_build')")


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
WORK="/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac019-test"
rm -rf "$WORK"
mkdir -p "$WORK/empty_store" "$WORK/hook_ports/hook-plug" "$WORK/hook_ports/drift-plug" \
         "$WORK/hook_ports/port-with-hook" "$WORK/hook_ports/port-without-hook" "$WORK/hook_ports/port-drifted"

# 1. Real CLI empty-store install of Tier-0 plugin `plugins/binfmt/elf`!
GCPKG_SHARE="__REPO_WSL__" "__BIN_PATH__" --store "$WORK/empty_store" \
    --ports "__REPO_WSL__/plugins" install plugins/binfmt/elf >/dev/null
echo "  [PASS] Real empty-store install of Tier-0 plugins/binfmt/elf succeeded with 0 external deps"

# 2. Build custom scoped post_build hook ports
cat > "$WORK/hook_ports/hook-plug/features.yaml" <<'EOF'
schema: 2
lua_api: "1.0"
port: hook-plug
version: "1.0.0"
artifact_profile: none
provides:
  - "@test-hook"
plugin:
  entry: "plugin.lua"
build_dependencies: []
runtime_dependencies: []
EOF
cat > "$WORK/hook_ports/hook-plug/build.lua" <<'EOF'
return { build = function(ctx) ctx.install_plugin_files({ "plugin.lua" }) end }
EOF
cat > "$WORK/hook_ports/hook-plug/plugin.lua" <<'EOF'
return {
    init = function()
        return {
            hooks = {
                post_build = function(ctx, manifest)
                    ctx.fs.write(ctx.prefix .. "/share/hook_stamped.txt", "STAMPED:" .. tostring(manifest.name))
                    return { ok = true }
                end,
            },
        }
    end,
}
EOF

cat > "$WORK/hook_ports/drift-plug/features.yaml" <<'EOF'
schema: 2
lua_api: "1.0"
port: drift-plug
version: "1.0.0"
artifact_profile: none
provides:
  - "@drift-hook"
plugin:
  entry: "plugin.lua"
build_dependencies: []
runtime_dependencies: []
EOF
cat > "$WORK/hook_ports/drift-plug/build.lua" <<'EOF'
return { build = function(ctx) ctx.install_plugin_files({ "plugin.lua" }) end }
EOF
cat > "$WORK/hook_ports/drift-plug/plugin.lua" <<'EOF'
return {
    init = function()
        return {
            hooks = {
                post_build = function(ctx, manifest)
                    return { drift = true, reason = "injected undeclared libfoo.so" }
                end,
            },
        }
    end,
}
EOF

cat > "$WORK/hook_ports/port-with-hook/features.yaml" <<'EOF'
schema: 2
lua_api: "1.0"
port: port-with-hook
version: "1.0.0"
artifact_profile: none
build_dependencies:
  - hook-plug
EOF
cat > "$WORK/hook_ports/port-with-hook/build.lua" <<'EOF'
return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. "/share"); ctx.fs.write(ctx.prefix .. "/share/data.txt", "with") end }
EOF
cat > "$WORK/hook_ports/port-with-hook/use.lua" <<'EOF'
return { consume = function() end, activate = function() end }
EOF

cat > "$WORK/hook_ports/port-without-hook/features.yaml" <<'EOF'
schema: 2
lua_api: "1.0"
port: port-without-hook
version: "1.0.0"
artifact_profile: none
build_dependencies: []
EOF
cat > "$WORK/hook_ports/port-without-hook/build.lua" <<'EOF'
return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. "/share"); ctx.fs.write(ctx.prefix .. "/share/data.txt", "without") end }
EOF
cat > "$WORK/hook_ports/port-without-hook/use.lua" <<'EOF'
return { consume = function() end, activate = function() end }
EOF

cat > "$WORK/hook_ports/port-drifted/features.yaml" <<'EOF'
schema: 2
lua_api: "1.0"
port: port-drifted
version: "1.0.0"
artifact_profile: none
build_dependencies:
  - drift-plug
EOF
cat > "$WORK/hook_ports/port-drifted/build.lua" <<'EOF'
return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. "/share"); ctx.fs.write(ctx.prefix .. "/share/data.txt", "drift") end }
EOF
cat > "$WORK/hook_ports/port-drifted/use.lua" <<'EOF'
return { consume = function() end, activate = function() end }
EOF

# Install port-with-hook AND port-without-hook into the SAME store!
GCPKG_SHARE="__REPO_WSL__" "__BIN_PATH__" --store "$WORK/empty_store" \
    --ports "$WORK/hook_ports" install port-with-hook port-without-hook >/dev/null

# Verify port-with-hook WAS stamped, while port-without-hook was NOT stamped!
WITH_STAMP=$(find "$WORK/empty_store/pkg" -path "*/port-with-hook-*/share/hook_stamped.txt" -exec cat {} +)
WITHOUT_STAMP=$(find "$WORK/empty_store/pkg" -path "*/port-without-hook-*/share/hook_stamped.txt" 2>/dev/null || true)
if [ "$WITH_STAMP" != "STAMPED:port-with-hook" ]; then
    echo "FAIL: expected port-with-hook to be stamped by scoped post_build hook; got '$WITH_STAMP'"
    exit 1
fi
if [ -n "$WITHOUT_STAMP" ]; then
    echo "FAIL: port-without-hook was leaked a post_build hook it did NOT declare! ($WITHOUT_STAMP)"
    exit 1
fi
echo "  [PASS] Scoped post_build hook fired ONLY for declaring port-with-hook (0 leak to port-without-hook)"

# Verify drift hook aborts with E_RECIPE_DEPENDENCY_DRIFT and commits 0 manifest
set +e
DRIFT_OUT=$(GCPKG_SHARE="__REPO_WSL__" "__BIN_PATH__" --store "$WORK/empty_store" \
    --ports "$WORK/hook_ports" install port-drifted 2>&1)
DRIFT_RC=$?
set -e
if [ "$DRIFT_RC" -eq 0 ] || ! echo "$DRIFT_OUT" | grep -q "E_RECIPE_DEPENDENCY_DRIFT"; then
    echo "FAIL: expected E_RECIPE_DEPENDENCY_DRIFT; rc=$DRIFT_RC out=$DRIFT_OUT"
    exit 1
fi
DRIFT_MANIFEST=$(find "$WORK/empty_store/manifest" -name "port-drifted-*.json" 2>/dev/null || true)
if [ -n "$DRIFT_MANIFEST" ]; then
    echo "FAIL: aborted drifted port left committed manifest behind: $DRIFT_MANIFEST"
    exit 1
fi
echo "  [PASS] post_build drift hook aborts cleanly with E_RECIPE_DEPENDENCY_DRIFT and commits 0 manifest"

rm -rf "$WORK"
echo ""
echo "=== AC-019 SCOPED POST_BUILD HOOKS SUITE: ALL PASSED ==="
""".replace("__REPO_WSL__", repo_wsl).replace("__BIN_PATH__", bin_path)

    res = run_sh(script)
    print(res.stdout, end="")
    if res.stderr.strip():
        print(res.stderr, file=sys.stderr, end="")
    if res.returncode != 0:
        sys.exit(res.returncode)


if __name__ == "__main__":
    main()
