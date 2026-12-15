#!/usr/bin/env python3
"""
AC-002 Live Compiled C++20 Multi-VM & Sealed `_ENV` Sandbox Verification Suite
(`tests/test_ac002_multivm.py`).

Executes against the REAL compiled C++20 `gcpkg` binary (`/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg`)
to verify every single contract of AC-002 (Red Line 1 / Boundary #75① / #17 / #58 / #69):
  1. Sealed `_ENV` isolation (main VM, worker VM, and `loadchunk_env` port sandbox):
     - Zero `io`/`debug`/`dofile`/`loadfile`/`load`/`collectgarbage`/`os.execute`/
       `os.remove`/`os.rename`/`os.exit`/`os.tmpname`/`package.loadlib`/`string.dump`.
     - Locked string metatable (`getmetatable("") == "gcpkg.string"`).
     - `sys.parallel_download == nil` (zero business concurrency primitives).
     - `loadchunk` / `loadchunk_env` reject forged binary Lua bytecode (`\x1bLua`).
     - `require()` rejects path-traversal/separator module names (`../`, `/tmp/x`).
     - Port stdlib poisoning (`string.gsub = evil; table.insert = evil`) cannot
       corrupt the microkernel's live `string`/`table` libraries.
  2. Multi-threaded `sys.parallel_map` across 8 real C++20 worker Lua VMs:
     - 64 concurrent tasks preserve exact output order & `GCPKG_WORKER_VM == true`.
     - Worker VM state isolation & `init_module`/`init_fn` (`gcpkg.worker_init`).
     - Cyclic Lua table (`t.a = t; t.b = t`) crosses `LuaValue` in O(1) without OOM/hang.
     - `fail_fast = true` stops claiming remaining items and marks skipped items cleanly.
  3. Multi-threaded `sys.parallel_dag` across 6 real C++20 worker Lua VMs:
     - 20-node multi-layer diamond DAG proves strict topological order (`pos[dep] < pos[node]`).
     - Upstream failure cascades `skipped = true` to all transitive dependents while
       independent branches (under `fail_fast = false`) still succeed.
     - Rejects self-loop (`A -> A`), 3-node cycle (`A -> B -> C -> A`), duplicate node IDs,
       and unknown deps under `strict_deps = true`.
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


def main():
    bin_path = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg"
    repo_wsl = "/mnt/f/SoftwareDevelop/gcpkg/gcpkg-cnb" if os.name == "nt" else str(ROOT)

    # Static zero-remnant check for `parallel_download` in Source/
    pd_hits = []
    for p in (ROOT / "Source").rglob("*"):
        if p.is_file() and p.suffix in {".h", ".hpp", ".cpp", ".c"}:
            if "parallel_download" in p.read_text(encoding="utf-8", errors="replace"):
                pd_hits.append(p.relative_to(ROOT).as_posix())
    if pd_hits:
        print(f"FAIL: `parallel_download` remnant found in Source/: {pd_hits}")
        sys.exit(1)
    print("[OK] Static check: 0 `parallel_download` occurrences in Source/")

    chk = run_sh(f"test -x {bin_path} && echo OK || echo MISSING")
    if "OK" not in chk.stdout:
        print("SKIP: compiled binary /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg not present in this environment")
        return

    lua_driver = r"""
local sandbox = require("gcpkg.sandbox")
local sys = gcpkg.sys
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

-- 1. Sealed `_ENV` & Primitive Purity in Main VM
check("main VM: banned globals stripped (io/debug/dofile/loadfile/load/collectgarbage)",
    io == nil and debug == nil and dofile == nil and loadfile == nil and load == nil and collectgarbage == nil)
check("main VM: dangerous os.* stripped (execute/remove/rename/exit/tmpname)",
    os.execute == nil and os.remove == nil and os.rename == nil and os.exit == nil and os.tmpname == nil)
check("main VM: package.loadlib/cpath/path/searchers stripped",
    package.loadlib == nil and package.cpath == nil and package.path == nil and package.searchers == nil)
check("main VM: string.dump stripped & string metatable locked",
    string.dump == nil and getmetatable("") == "gcpkg.string")
check("main VM: sys.parallel_download absent (zero business concurrency primitives)",
    sys.parallel_download == nil)
check("main VM: GCPKG_WORKER_VM is nil/false on coordinator", not GCPKG_WORKER_VM)

-- 2. `require()` path traversal hardening
local okTrav1, errTrav1 = pcall(require, "../etc/passwd")
local okTrav2, errTrav2 = pcall(require, "/tmp/evil")
local okTrav3, errTrav3 = pcall(require, "gcpkg..util")
check("require() rejects path-traversal & slash module names with E_SANDBOX_VIOLATION",
    (not okTrav1) and tostring(errTrav1):find("E_SANDBOX_VIOLATION", 1, true) ~= nil
    and (not okTrav2) and tostring(errTrav2):find("E_SANDBOX_VIOLATION", 1, true) ~= nil
    and (not okTrav3) and tostring(errTrav3):find("E_SANDBOX_VIOLATION", 1, true) ~= nil)

-- 3. `loadchunk` & `loadchunk_env` text-only mode ("t") rejects binary bytecode + isolates stdlib
local tmpRoot = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac002-test"
local binFile = tmpRoot .. "/forged_bytecode.lua"
sys.write(binFile, "\27Lua\x54\x00\x19\x93\r\n\x1a\nfake_bytecode")
local okBin1, errBin1 = pcall(sys.loadchunk, binFile)
local okBin2, errBin2 = pcall(sys.loadchunk_env, binFile, sandbox.create_env({}))
check("loadchunk & loadchunk_env reject forged binary Lua bytecode (mode 't')",
    (not okBin1) and tostring(errBin1):lower():find("binary", 1, true) ~= nil
    and (not okBin2) and tostring(errBin2):lower():find("binary", 1, true) ~= nil)

local poisonFile = tmpRoot .. "/poison_port.lua"
sys.write(poisonFile, [[
    string.gsub = function() return "POISONED" end
    table.insert = function() error("POISONED_TABLE") end
    return {
        has_sys = (gcpkg and gcpkg.sys ~= nil),
        has_dump = (string.dump ~= nil),
        str_mt = getmetatable(""),
        poisoned_local = string.gsub("abc", "a", "z"),
    }
]])
local poisonRes = sandbox.load_file(poisonFile, {})
local tProbe = { 1 }
table.insert(tProbe, 2)
check("loadchunk_env port sandbox blocks gcpkg.sys, string.dump, metatable escape, AND stdlib poisoning",
    poisonRes.has_sys == false and poisonRes.has_dump == false and poisonRes.str_mt == "gcpkg.string"
    and poisonRes.poisoned_local == "POISONED"
    and string.gsub("abc", "a", "z") == "zbc" and #tProbe == 2)

-- 4. Multi-threaded `sys.parallel_map` across 8 C++20 worker Lua VMs (64 items)
local mapItems = {}
for i = 1, 64 do
    mapItems[i] = { idx = i, label = "item-" .. tostring(i), nested = { a = i * 3, b = (i % 2 == 0) } }
end
local mapRes = sys.parallel_map(mapItems, "ac002_worker", "compute_item", {
    jobs = 8,
    init_module = "ac002_worker",
    init_fn = "init_worker",
    shared = { factor = 7, tag = "multi-vm" },
})
local mapAllOk = (#mapRes == 64)
for i = 1, 64 do
    local r = mapRes[i]
    if not r or not r.ok or type(r.value) ~= "table"
       or r.value.idx ~= i
       or r.value.answer ~= (i * 3 * 7)
       or r.value.is_worker ~= true
       or r.value.inited ~= true
       or r.value.banned_clean ~= true
       or r.value.str_mt ~= "gcpkg.string" then
        mapAllOk = false
        break
    end
end
check("parallel_map: 64 tasks across 8 concurrent C++20 worker VMs preserve order, init, & sealed _ENV", mapAllOk)
check("parallel_map: worker global mutations never leak into coordinator VM", _G.WORKER_MUTATION == nil)

-- 5. Cyclic Lua table crossing `LuaValue::fromLua` in O(1) without OOM/hang
local cyc = { name = "cyclic-node" }
cyc.self_a = cyc
cyc.self_b = cyc
local cycRes = sys.parallel_map({ cyc }, "ac002_worker", "echo_cyclic", { jobs = 2 })
check("LuaValue::fromLua breaks multi-branch cyclic tables cleanly in O(1) (no hang/OOM)",
    #cycRes == 1 and cycRes[1].ok == true and cycRes[1].value.name == "cyclic-node" and cycRes[1].value.self_a == nil)

-- 6. `parallel_map` with `fail_fast = true`
local ffItems = {}
for i = 1, 32 do ffItems[i] = { idx = i, fail_at = 2 } end
local ffRes = sys.parallel_map(ffItems, "ac002_worker", "maybe_fail", { jobs = 4, fail_fast = true })
local sawFail, sawSkipped = false, false
for i = 1, #ffRes do
    if ffRes[i].ok == false and ffRes[i].skipped then sawSkipped = true
    elseif ffRes[i].ok == false then sawFail = true end
end
check("parallel_map: fail_fast=true propagates error and marks unexecuted tasks skipped", sawFail and sawSkipped)

-- 7. Multi-threaded `sys.parallel_dag`: 20-node multi-layer diamond DAG across 6 worker VMs
local dagNodes = {
    { id = "rootA", deps = {}, payload = { w = 1 } },
    { id = "rootB", deps = {}, payload = { w = 2 } },
    { id = "rootC", deps = {}, payload = { w = 3 } },
}
for i = 1, 6 do
    dagNodes[#dagNodes + 1] = { id = "L1_" .. i, deps = { (i % 2 == 0) and "rootA" or "rootB", "rootC" }, payload = { w = i + 10 } }
end
for i = 1, 6 do
    dagNodes[#dagNodes + 1] = { id = "L2_" .. i, deps = { "L1_" .. i, "L1_" .. ((i % 6) + 1) }, payload = { w = i + 20 } }
end
for i = 1, 4 do
    dagNodes[#dagNodes + 1] = { id = "L3_" .. i, deps = { "L2_" .. i, "L2_" .. (i + 2) }, payload = { w = i + 30 } }
end
dagNodes[#dagNodes + 1] = { id = "sink", deps = { "L3_1", "L3_2", "L3_3", "L3_4" }, payload = { w = 99 } }

local dagOut = sys.parallel_dag(dagNodes, "ac002_worker", "dag_step", {
    jobs = 6,
    strict_deps = true,
    init_module = "ac002_worker",
    init_fn = "init_worker",
    shared = { tag = "dag-vm" },
})
local pos = {}
for idx, id in ipairs(dagOut.order or {}) do pos[id] = idx end
local topoValid = (dagOut.ok == true and #(dagOut.order or {}) == 20)
for _, nd in ipairs(dagNodes) do
    local r = dagOut.results[nd.id]
    if not r or not r.ok or r.value.is_worker ~= true or r.value.worker_jobs < 1 then
        topoValid = false
    end
    for _, dep in ipairs(nd.deps) do
        if not pos[dep] or not pos[nd.id] or pos[dep] >= pos[nd.id] then
            topoValid = false
        end
    end
end
check("parallel_dag: 20-node diamond DAG across 6 worker VMs proves strict topological ordering", topoValid)

-- 8. `parallel_dag`: upstream failure cascades `skipped=true` to dependents while independent branch succeeds (`fail_fast=false`)
local failDag = {
    { id = "bad_root",  deps = {},           payload = { should_fail = true } },
    { id = "bad_child", deps = {"bad_root"}, payload = {} },
    { id = "bad_grand", deps = {"bad_child"},payload = {} },
    { id = "good_root", deps = {},           payload = { should_fail = false } },
    { id = "good_leaf", deps = {"good_root"},payload = { should_fail = false } },
}
local failDagOut = sys.parallel_dag(failDag, "ac002_worker", "dag_step", { jobs = 4, fail_fast = false })
check("parallel_dag: upstream failure cascades skipped=true while independent branch succeeds",
    failDagOut.ok == false
    and failDagOut.results.bad_root.ok == false and failDagOut.results.bad_root.skipped == false
    and failDagOut.results.bad_child.skipped == true
    and failDagOut.results.bad_grand.skipped == true
    and failDagOut.results.good_root.ok == true
    and failDagOut.results.good_leaf.ok == true)

-- 9. `parallel_dag`: cycle, self-loop, duplicate ID, & strict_deps unknown dep rejection
local okSelf, errSelf = pcall(sys.parallel_dag, { { id = "A", deps = { "A" } } }, "ac002_worker", "dag_step", {})
local okCyc, errCyc = pcall(sys.parallel_dag, {
    { id = "A", deps = { "C" } }, { id = "B", deps = { "A" } }, { id = "C", deps = { "B" } }
}, "ac002_worker", "dag_step", {})
local okDup, errDup = pcall(sys.parallel_dag, {
    { id = "X", deps = {} }, { id = "X", deps = {} }
}, "ac002_worker", "dag_step", {})
local okUnk, errUnk = pcall(sys.parallel_dag, {
    { id = "A", deps = { "MISSING_NODE" } }
}, "ac002_worker", "dag_step", { strict_deps = true })
check("parallel_dag: rejects self-loop A->A", (not okSelf) and tostring(errSelf):find("self-dependency cycle", 1, true) ~= nil)
check("parallel_dag: rejects 3-node cycle A->B->C->A", (not okCyc) and tostring(errCyc):find("dependency cycle", 1, true) ~= nil)
check("parallel_dag: rejects duplicate node id", (not okDup) and tostring(errDup):find("duplicate node id", 1, true) ~= nil)
check("parallel_dag: strict_deps=true rejects unknown dependency", (not okUnk) and tostring(errUnk):find("unknown node", 1, true) ~= nil)

print(string.format("AC-002 LIVE C++20 MULTI-VM SUITE: %d passed, %d failed", pass, fail))
return (fail == 0) and 0 or 1
"""

    worker_mod = r"""
local M = {}
local _inited = false

function M.init_worker(shared)
    _inited = true
    _G.WORKER_MUTATION = "isolated-" .. tostring(shared and shared.tag or "")
    return true
end

function M.compute_item(item, shared)
    local bannedClean = (io == nil and debug == nil and dofile == nil and loadfile == nil
                         and load == nil and os.execute == nil and string.dump == nil
                         and gcpkg.sys.parallel_download == nil)
    return {
        idx = item.idx,
        answer = item.nested.a * (shared and shared.factor or 1),
        is_worker = (GCPKG_WORKER_VM == true),
        inited = _inited,
        banned_clean = bannedClean,
        str_mt = getmetatable(""),
    }
end

function M.echo_cyclic(item)
    return { name = item.name, self_a = item.self_a }
end

function M.maybe_fail(item)
    gcpkg.sys.sleep_ms(10)
    if item.idx == item.fail_at then
        error("deliberate failure at item " .. tostring(item.idx))
    end
    return item.idx
end

function M.dag_step(task, shared)
    gcpkg.sys.sleep_ms(5)
    if task.payload and task.payload.should_fail then
        error("deliberate dag failure on " .. tostring(task.id))
    end
    return {
        id = task.id,
        is_worker = (GCPKG_WORKER_VM == true),
        worker_jobs = task.worker_jobs,
        inited = _inited,
        tag = shared and shared.tag or "",
    }
end

return M
"""

    script = f"""set -e
rm -rf /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac002-test && mkdir -p /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac002-test/lua
cp -r {repo_wsl}/lua/gcpkg /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac002-test/lua/gcpkg
cat > /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac002-test/lua/ac002_worker.lua <<'WORKEOF'
{worker_mod}
WORKEOF
cat > /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac002-test/lua/main.lua <<'MAINEOF'
return {{
  run = function()
{lua_driver}
  end
}}
MAINEOF
GCPKG_SHARE=/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac002-test {bin_path}
RC=$?
rm -rf /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac002-test
exit $RC
"""
    res = run_sh(script)
    print(res.stdout, end="")
    if res.stderr.strip():
        print(res.stderr, file=sys.stderr, end="")
    if res.returncode != 0:
        sys.exit(res.returncode)


if __name__ == "__main__":
    main()
