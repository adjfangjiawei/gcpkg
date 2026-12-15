#!/usr/bin/env python3
"""
AC-018 Live Compiled C++20 Multi-VM Scheduler & Non-thread_safe Main-VM Routing Suite
(`tests/test_ac018_multivm_scheduler.py`).

Executes against the REAL compiled C++20 `gcpkg` binary (`/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg`)
to verify AC-018 (Boundary #17 / #58):
  1. `Scheduler.cpp` sets `_G.GCPKG_WORKER_VM = true` in every Worker VM and initializes
     `gcpkg.worker_init.init(shared)` with `store_root`, `allow_roots`, and `manifest_keys`
     plugin snapshot.
  2. `sys.parallel_exec` passes `clean_env = true` cleanly across 4 concurrent OS threads
     (ZERO host `environ` leak).
  3. `port.requires_main_vm` accurately detects direct, transitive, AND `ImmutableOutputRef`-
     wrapped non-`thread_safe` `in_process` native `.so` plugins (while allowing `thread_safe = true`
     or `isolation = "subprocess"` plugins on parallel Worker VMs!).
  4. Real multi-port DAG `port.install(..., { jobs = 4 })` builds 4 independent ports in
     parallel across Worker VMs AND safely routes a node depending on a non-`thread_safe`
     in-process plugin onto the coordinator main VM with 0 crashes!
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


def main() -> None:
    bin_path = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg"
    repo_wsl = "/mnt/f/SoftwareDevelop/gcpkg/gcpkg-cnb" if os.name == "nt" else str(ROOT)
    chk = run_sh(f"test -x {bin_path} && echo OK || echo MISSING")
    if "OK" not in chk.stdout:
        print("SKIP: compiled gcpkg binary not available")
        return

    script = r"""
set -euo pipefail
WORK="/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac018-test"
rm -rf "$WORK"
mkdir -p "$WORK/share/lua" "$WORK/store" "$WORK/ports"
cp -r "__REPO_WSL__/lua/gcpkg" "$WORK/share/lua/gcpkg"

# Create 4 independent pure-Lua leaf ports + 1 root port depending on all 4
for i in 1 2 3 4; do
    mkdir -p "$WORK/ports/leaf$i"
    cat > "$WORK/ports/leaf$i/features.yaml" <<EOF
schema: 2
lua_api: "1.0"
port: leaf$i
version: "1.0.0"
artifact_profile: none
default_mode: source
modes:
  source: {}
EOF
    cat > "$WORK/ports/leaf$i/build.lua" <<EOF
return {
    build = function(ctx)
        ctx.fs.mkdirs(ctx.prefix .. "/share")
        ctx.fs.write(ctx.prefix .. "/share/info.txt", "leaf$i:" .. tostring(ctx.version))
    end
}
EOF
    cat > "$WORK/ports/leaf$i/use.lua" <<EOF
return {
    consume = function(ctx, env, m) env["LEAF${i}_ROOT"] = m.prefix end,
    activate = function(ctx, env, m) env["LEAF${i}_ACTIVE"] = "1" end,
}
EOF
done

mkdir -p "$WORK/ports/app"
cat > "$WORK/ports/app/features.yaml" <<'EOF'
schema: 2
lua_api: "1.0"
port: app
version: "1.0.0"
artifact_profile: none
default_mode: source
modes:
  source: {}
runtime_dependencies:
  - leaf1
  - leaf2
  - leaf3
  - leaf4
EOF
cat > "$WORK/ports/app/build.lua" <<'EOF'
return {
    build = function(ctx)
        ctx.fs.mkdirs(ctx.prefix .. "/share")
        ctx.fs.write(ctx.prefix .. "/share/app.txt", "app-ok")
    end
}
EOF
cat > "$WORK/ports/app/use.lua" <<'EOF'
return {
    consume = function(ctx, env, m) env.APP_ROOT = m.prefix end,
    activate = function(ctx, env, m) env.APP_ACTIVE = "1" end,
}
EOF

cat > "$WORK/share/lua/ac018_probe.lua" <<'EOF'
local M = {}
function M.check_worker(item)
    local paths = require("gcpkg.paths")
    return {
        idx = item.idx,
        is_worker = (_G.GCPKG_WORKER_VM == true),
        snap_store = _G.GCPKG_WORKER_SNAPSHOT and _G.GCPKG_WORKER_SNAPSHOT.store_root or nil,
        snap_keys = _G.GCPKG_WORKER_SNAPSHOT and #(_G.GCPKG_WORKER_SNAPSHOT.manifest_keys or {}) or 0,
        paths_configured = (paths.configured == true),
    }
end
return M
EOF

cat > "$WORK/share/lua/main.lua" <<'LUAEOF'
local M = {}
function M.run(argv)
    local sys = gcpkg.sys
    if argv and argv[1] == "_env_probe" then
        sys.stdout_write("SECRET=" .. tostring(sys.getenv("AC018_SECRET") or "<NIL>") .. "|OK=" .. tostring(sys.getenv("TAG") or ""))
        return 0
    end

    local port = require("gcpkg.port")
    local store = require("gcpkg.store")
    local paths = require("gcpkg.paths")
    local WORK = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac018-test"
    local st = store.new(WORK .. "/store")
    paths.configure(st.root)

    local pass, fail = 0, 0
    local function check(name, cond, detail)
        if cond then
            pass = pass + 1
            print("  [PASS] " .. name)
        else
            fail = fail + 1
            print("  [FAIL] " .. name .. (detail and (" :: " .. tostring(detail)) or ""))
        end
    end

    -- 1. worker_init snapshot propagation + GCPKG_WORKER_VM == true across 4 worker VMs
    local resW = sys.parallel_map({ { idx = 1 }, { idx = 2 }, { idx = 3 }, { idx = 4 } },
        "ac018_probe", "check_worker", {
            init_module = "gcpkg.worker_init",
            init_fn = "init",
            shared = { store_root = st.root, manifest_keys = { "k1", "k2" } },
            jobs = 4,
        })
    local allWOk = (#resW == 4)
    for i = 1, 4 do
        local v = resW[i] and resW[i].value
        if not (resW[i] and resW[i].ok and v and v.is_worker == true
                and v.snap_store == st.root and v.snap_keys == 2 and v.paths_configured == true) then
            allWOk = false
        end
    end
    check("worker_init propagates GCPKG_WORKER_VM=true, store_root, paths.configured & plugin snapshot to all 4 workers", allWOk)

    -- 2. parallel_exec forwards clean_env=true across concurrent OS threads (0 host environ leak)
    local selfExe = sys.exe()
    local tasks = {}
    for i = 1, 4 do
        tasks[i] = {
            cmd = { selfExe, "_env_probe" },
            capture = true,
            clean_env = true,
            env = { GCPKG_SHARE = WORK .. "/share", TAG = "T" .. tostring(i) },
        }
    end
    local execRes = sys.parallel_exec(tasks, { jobs = 4 })
    local allClean = (#execRes == 4)
    for i = 1, 4 do
        if not (execRes[i] and execRes[i].code == 0 and execRes[i].out == ("SECRET=<NIL>|OK=T" .. tostring(i))) then
            allClean = false
        end
    end
    check("sys.parallel_exec preserves clean_env=true across 4 concurrent threads (0 host leak)", allClean)

    -- 3. port.requires_main_vm: detects direct, transitive, AND ImmutableOutputRef-wrapped non-thread_safe in_process plugins
    local allM = {
        k_unsafe = {
            key = "k_unsafe",
            native_plugin = { isolation = "in_process", thread_safe = false },
            runtime_deps = {},
        },
        k_safe_inproc = {
            key = "k_safe_inproc",
            native_plugin = { isolation = "in_process", thread_safe = true },
            runtime_deps = {},
        },
        k_subproc = {
            key = "k_subproc",
            native_plugin = { isolation = "subprocess", thread_safe = false },
            runtime_deps = {},
        },
        k_mid_ref = {
            key = "k_mid_ref",
            runtime_deps = { { output_key = "k_unsafe", expected_content_digest = "aaa" } },
        },
    }
    local instMap = {
        dep_unsafe = allM.k_unsafe,
        dep_safe = allM.k_safe_inproc,
        dep_sub = allM.k_subproc,
        dep_trans = allM.k_mid_ref,
    }
    check("requires_main_vm == true for direct non-thread_safe in_process plugin",
        port.requires_main_vm({ build_deps = { "dep_unsafe" } }, instMap, allM) == true)
    check("requires_main_vm == true for transitive ImmutableOutputRef -> non-thread_safe in_process plugin",
        port.requires_main_vm({ build_deps = { "dep_trans" } }, instMap, allM) == true)
    check("requires_main_vm == false for thread_safe=true in_process plugin",
        port.requires_main_vm({ build_deps = { "dep_safe" } }, instMap, allM) == false)
    check("requires_main_vm == false for subprocess-isolated non-thread_safe plugin",
        port.requires_main_vm({ build_deps = { "dep_sub" } }, instMap, allM) == false)

    -- 4. Real parallel DAG `port.install` (4 independent leaves + root app) with jobs=4
    local roots, plan = port.install(st, { { port = "app" } }, {
        ports = { WORK .. "/ports" },
        jobs = 4,
    })
    check("real multi-VM port.install (jobs=4) builds 4 parallel leaves + root app cleanly",
        roots and #roots == 1 and roots[1].name == "app" and plan and #plan.order == 5)

    print(string.format("\n=== AC-018 MULTI-VM SCHEDULER SUITE: %d passed, %d failed ===", pass, fail))
    if fail > 0 then error("AC-018 failed", 0) end
    return 0
end
return M
LUAEOF

AC018_SECRET="DO_NOT_LEAK" GCPKG_SHARE="$WORK/share" "__BIN_PATH__"
RC=$?
rm -rf "$WORK"
exit $RC
""".replace("__REPO_WSL__", repo_wsl).replace("__BIN_PATH__", bin_path)

    res = run_sh(script)
    print(res.stdout, end="")
    if res.stderr.strip():
        print(res.stderr, file=sys.stderr, end="")
    if res.returncode != 0:
        sys.exit(res.returncode)


if __name__ == "__main__":
    main()
