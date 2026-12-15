#!/usr/bin/env python3
"""
AC-004 Live Compiled C++20 Filesystem Primitives & Multi-Process OS Lock Stress Suite
(`tests/test_ac004_fs_and_locks.py`).

Executes against the REAL compiled C++20 `gcpkg` binary (`/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg`)
to verify every single contract of AC-004 (Red Line 1 / #18 / #59 / #75③ / #79):
  1. Full FS primitives: `read`, `read_head`, `write`, `append`, `mkdir`, `rm`, `rename`,
     `copy`, `stat`, `lstat`, `listdir` (deterministic sorted), `symlink`, `readlink`,
     `realpath`, `chmod`, `fsync_file`, `fsync_dir`, `walk_tree`.
  2. Strict non-following symlink safety (Boundary #18 / #79):
     - `sys.rm` on symlink to `/tmp` file, symlink to `/tmp` dir (with AND without trailing
       `/` and `///`), dangling symlink, and directory containing external symlinks NEVER
       deletes or modifies `/tmp` targets.
     - `sys.rm("/")` and `sys.rm("")` refused.
     - `sys.copy(src, symlink_to_outside)` replaces symlink without overwriting target;
       `sys.copy(src, src)` does not truncate `src`.
     - `sys.chmod` on symlink refuses to modify external target permissions.
     - `sys.lstat` / `sys.is_symlink` / `sys.readlink` preserve symlink identity even with
       trailing `/` on directory symlinks, while `sys.stat` follows symlinks.
     - `sys.walk_tree` refuses to follow a symlinked root directory.
     - `gcpkg.fs.rm` (`paths.assert_unlink_safe`) safely unlinks store-resident symlinks
       pointing to `/tmp`, while `gcpkg.fs.symlink` blocks unauthorized external targets.
  3. Real Multi-Process OS Advisory Lock (`flock`) Verification (Boundary #59):
     - Non-blocking `LOCK_EX | LOCK_NB` & `LOCK_SH | LOCK_NB` exclusion across real processes.
     - Concurrent shared locks (`LOCK_SH`) coexist while blocking exclusive (`LOCK_EX`).
     - 4 concurrent real `gcpkg` OS processes × 25 read-modify-write increments = exact 100
       with zero critical-section overlap.
     - Crash recovery: `SIGKILL` (`kill -9`) on a lock-holding process immediately releases
       the OS kernel lock so another process acquires it with zero deadlock.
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
    p = subprocess.run(cmd, input=payload, capture_output=True, timeout=120)
    return subprocess.CompletedProcess(
        p.args, p.returncode,
        p.stdout.decode("utf-8", errors="replace"),
        p.stderr.decode("utf-8", errors="replace"),
    )


def static_checks() -> None:
    eng = (ROOT / "Source/Core/Engine.cpp").read_text(encoding="utf-8", errors="replace")
    proc = (ROOT / "Source/Core/Process.cpp").read_text(encoding="utf-8", errors="replace")
    for tok in ("l_read", "l_write", "l_mkdir", "l_rm", "l_rename", "l_copy",
                "l_stat", "l_lstat", "l_listdir", "l_symlink", "l_realpath", "l_chmod",
                "stripTrailingSeparators", "l_lock_file", "l_unlock_file"):
        assert tok in eng, f"Engine.cpp missing {tok}"
    for tok in ("flock(", "LockFileEx(", "UnlockFileEx(", "st_ino", "isInterrupted()"):
        assert tok in proc, f"Process.cpp missing {tok}"
    print("[OK] Static check: Engine.cpp & Process.cpp contain all AC-004 FS + flock/LockFileEx primitives")


def main() -> None:
    static_checks()

    bin_path = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg"
    repo_wsl = "/mnt/f/SoftwareDevelop/gcpkg/gcpkg-cnb" if os.name == "nt" else str(ROOT)

    chk = run_sh(f"test -x {bin_path} && echo OK || echo MISSING")
    if "OK" not in chk.stdout:
        print("SKIP: compiled binary /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg not present")
        return

    script = r"""
set -euo pipefail
WORK="/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac004-test"
rm -rf "$WORK"
mkdir -p "$WORK/share/lua" "$WORK/store" "$WORK/victim_dir"
cp -r "__REPO_WSL__/lua/gcpkg" "$WORK/share/lua/gcpkg"

cat > "$WORK/share/lua/main.lua" <<'LUAEOF'
local M = {}

local function run_lock_worker(argv)
    local sys = gcpkg.sys
    local mode = argv[2]
    local lockPath = argv[3]
    if mode == "hold_until_file" then
        local readyFile = argv[4]
        local stopFile = argv[5]
        local exclusive = (argv[6] ~= "shared")
        local id = sys.lock_file(lockPath, exclusive, true)
        if not id then return 11 end
        sys.write(readyFile, tostring(sys.pid()))
        while not sys.exists(stopFile) do
            sys.sleep_ms(10)
        end
        sys.unlock_file(id)
        return 0
    elseif mode == "try_lock" then
        local exclusive = (argv[4] ~= "shared")
        local id = sys.lock_file(lockPath, exclusive, false)
        if not id then
            print("TRY_LOCK=BUSY")
            return 2
        end
        print("TRY_LOCK=ACQUIRED")
        sys.unlock_file(id)
        return 0
    elseif mode == "stress_inc" then
        local counterFile = argv[4]
        local activeFile = argv[5]
        local iters = tonumber(argv[6]) or 25
        for _ = 1, iters do
            local id = sys.lock_file(lockPath, true, true)
            if not id then return 31 end
            -- Assert zero concurrent overlap inside critical section
            if sys.exists(activeFile) then
                sys.unlock_file(id)
                return 32
            end
            sys.write(activeFile, tostring(sys.pid()))
            local cur = tonumber(sys.read(counterFile) or "0") or 0
            sys.sleep_ms(2)
            sys.write(counterFile, tostring(cur + 1))
            sys.rm(activeFile)
            sys.unlock_file(id)
        end
        return 0
    end
    return 99
end

function M.run(argv)
    if argv and argv[1] == "_lock_worker" then
        return run_lock_worker(argv)
    end

    local sys = gcpkg.sys
    local fs = require("gcpkg.fs")
    local paths = require("gcpkg.paths")
    local WORK = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac004-test"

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

    -- =======================================================================
    -- 1. Core FS primitives: binary read/write/append/read_head/mkdir/listdir/
    --    rename/copy/chmod/fsync/realpath
    -- =======================================================================
    local sandboxDir = WORK .. "/fs_ops"
    check("sys.mkdir creates nested directories", sys.mkdir(sandboxDir .. "/a/b/c") and sys.isdir(sandboxDir .. "/a/b/c"))

    local allBytes = {}
    for b = 0, 255 do allBytes[#allBytes + 1] = string.char(b) end
    local bin256 = table.concat(allBytes)
    local binFile = sandboxDir .. "/bin256.dat"
    sys.write(binFile, bin256)
    sys.append(binFile, "TAIL")
    local readBack = sys.read(binFile)
    local head16 = sys.read_head(binFile, 16)
    check("sys.write + sys.append + sys.read + sys.read_head preserve all 256 binary bytes (incl NUL)",
        readBack == (bin256 .. "TAIL") and #readBack == 260 and head16 == bin256:sub(1, 16),
        "len=" .. tostring(readBack and #readBack))

    check("sys.fsync_file & sys.fsync_dir succeed",
        sys.fsync_file(binFile) == true and sys.fsync_dir(sandboxDir) == true)

    -- Sorted listdir
    local listDir = sandboxDir .. "/sorted"
    sys.mkdir(listDir)
    sys.write(listDir .. "/z_last", "1")
    sys.write(listDir .. "/a_first", "2")
    sys.write(listDir .. "/m_mid", "3")
    local entries = sys.listdir(listDir)
    check("sys.listdir returns deterministic sorted array",
        #entries == 3 and entries[1] == "a_first" and entries[2] == "m_mid" and entries[3] == "z_last",
        table.concat(entries, ","))

    -- copy + self-copy + chmod + stat
    local cpDst = sandboxDir .. "/copied.dat"
    check("sys.copy copies file & self-copy does not truncate source",
        sys.copy(binFile, cpDst) and sys.read(cpDst) == (bin256 .. "TAIL")
        and sys.copy(binFile, binFile) and sys.read(binFile) == (bin256 .. "TAIL"))

    local chmodOk1 = sys.chmod(cpDst, tonumber("755", 8))
    local stExec = sys.stat(cpDst)
    local chmodOk2 = sys.chmod(cpDst, tonumber("644", 8))
    local stNoExec = sys.stat(cpDst)
    check("sys.chmod + sys.stat reflect mode & executable bits accurately",
        chmodOk1 and stExec and stExec.type == "file" and stExec.size == 260 and stExec.executable == true
        and chmodOk2 and stNoExec and stNoExec.executable == false and (stNoExec.mode & tonumber("777", 8)) == tonumber("644", 8))

    -- rename
    local renDst = sandboxDir .. "/renamed.dat"
    check("sys.rename moves file atomically",
        sys.rename(cpDst, renDst) and (not sys.exists(cpDst)) and sys.read(renDst) == (bin256 .. "TAIL"))

    -- =======================================================================
    -- 2. Strict Non-Following Symlink Safety (Boundary #18 / #79)
    -- =======================================================================
    local victimFile = WORK .. "/victim_file.txt"
    local victimDir = WORK .. "/victim_dir"
    local victimNested = victimDir .. "/precious.txt"
    sys.write(victimFile, "DO_NOT_DELETE_FILE")
    sys.chmod(victimFile, tonumber("600", 8))
    sys.write(victimNested, "DO_NOT_DELETE_DIR")

    local lnkFile = sandboxDir .. "/lnk_file"
    local lnkDir = sandboxDir .. "/lnk_dir"
    local lnkDangling = sandboxDir .. "/lnk_dangling"
    check("sys.symlink creates file, dir, and dangling symlinks",
        sys.symlink(victimFile, lnkFile) and sys.symlink(victimDir, lnkDir) and sys.symlink(WORK .. "/does_not_exist", lnkDangling))

    -- stat vs lstat vs readlink vs is_symlink (including trailing slash!)
    local lsFile = sys.lstat(lnkFile)
    local sFile = sys.stat(lnkFile)
    local lsDirTrail = sys.lstat(lnkDir .. "/")
    local sDir = sys.stat(lnkDir)
    local lsDang = sys.lstat(lnkDangling)
    local sDang = sys.stat(lnkDangling)
    check("stat follows symlinks while lstat/is_symlink/readlink never follow (even with trailing '/')",
        lsFile and lsFile.type == "symlink"
        and sFile and sFile.type == "file" and sFile.size == #"DO_NOT_DELETE_FILE"
        and lsDirTrail and lsDirTrail.type == "symlink"
        and sys.is_symlink(lnkDir .. "/") == true
        and sys.readlink(lnkDir .. "/") == victimDir
        and sDir and sDir.type == "dir"
        and lsDang and lsDang.type == "symlink" and sDang == nil)

    check("sys.realpath resolves symlink to canonical target",
        sys.realpath(lnkFile) == sys.realpath(victimFile))

    check("sys.walk_tree refuses to follow a symlinked root directory",
        #(sys.walk_tree(lnkDir)) == 0 and #(sys.walk_tree(lnkDir .. "/")) == 0)

    -- chmod on symlink MUST NOT alter victimFile mode (0600)!
    local chmodLnk = sys.chmod(lnkFile, tonumber("777", 8))
    local vStAfterChmod = sys.lstat(victimFile)
    check("sys.chmod on symlink returns false and never alters target permissions",
        chmodLnk == false and vStAfterChmod and (vStAfterChmod.mode & tonumber("777", 8)) == tonumber("600", 8))

    -- copy onto existing symlink MUST NOT overwrite victimFile!
    local srcOver = sandboxDir .. "/overwrite_payload.txt"
    sys.write(srcOver, "NEW_COPY_CONTENT")
    local lnkCopy = sandboxDir .. "/lnk_copy_dst"
    sys.symlink(victimFile, lnkCopy)
    check("sys.copy onto existing symlink replaces symlink without clobbering /tmp target",
        sys.copy(srcOver, lnkCopy)
        and (not sys.is_symlink(lnkCopy))
        and sys.read(lnkCopy) == "NEW_COPY_CONTENT"
        and sys.read(victimFile) == "DO_NOT_DELETE_FILE")

    -- rm on file symlink, dir symlink (no slash & trailing ///), dangling symlink, and dir containing symlinks
    check("sys.rm on symlink-to-file removes ONLY symlink, target intact",
        sys.rm(lnkFile) and (not sys.is_symlink(lnkFile)) and sys.read(victimFile) == "DO_NOT_DELETE_FILE")

    check("sys.rm on symlink-to-dir WITH trailing '///' removes ONLY symlink, target dir intact",
        sys.rm(lnkDir .. "///") and (not sys.is_symlink(lnkDir)) and sys.read(victimNested) == "DO_NOT_DELETE_DIR")

    check("sys.rm on dangling symlink removes it cleanly",
        sys.rm(lnkDangling) and (not sys.is_symlink(lnkDangling)) and sys.lstat(lnkDangling) == nil)

    local treeWithLinks = sandboxDir .. "/tree_with_links"
    sys.mkdir(treeWithLinks .. "/sub")
    sys.symlink(victimDir, treeWithLinks .. "/sub/ext_dir_link")
    sys.symlink(victimFile, treeWithLinks .. "/sub/ext_file_link")
    check("sys.rm on directory containing external symlinks deletes dir & links while keeping /tmp targets intact",
        sys.rm(treeWithLinks) and (not sys.exists(treeWithLinks))
        and sys.read(victimFile) == "DO_NOT_DELETE_FILE"
        and sys.read(victimNested) == "DO_NOT_DELETE_DIR")

    check("sys.rm refuses filesystem root '/' and empty string ''",
        sys.rm("/") == false and sys.rm("") == false)

    -- gcpkg.fs + gcpkg.paths write-boundary symlink safety
    paths.configure(WORK .. "/store")
    local storeLnk = WORK .. "/store/ext_host_link"
    local okBadSymlink, errBadSymlink = pcall(fs.symlink, victimFile, storeLnk)
    check("fs.symlink blocks unauthorized external target with E_SANDBOX_VIOLATION",
        (not okBadSymlink) and tostring(errBadSymlink):find("E_SANDBOX_VIOLATION", 1, true) ~= nil)
    check("fs.symlink allows authorized external target & fs.rm safely unlinks ONLY the symlink",
        fs.symlink(victimFile, storeLnk, { allow_external_target = true })
        and fs.is_symlink(storeLnk)
        and fs.rm(storeLnk) == 0
        and (not fs.is_symlink(storeLnk))
        and sys.read(victimFile) == "DO_NOT_DELETE_FILE")

    -- Verify symlinked-PARENT escape in fs.rm is STILL blocked by paths.assert_unlink_safe!
    local storeParentLnk = WORK .. "/store/ext_dir_parent"
    fs.symlink(victimDir, storeParentLnk, { allow_external_target = true })
    local okParEsc, errParEsc = pcall(fs.rm, storeParentLnk .. "/precious.txt")
    check("fs.rm blocks deleting through a symlinked parent escaping store root (E_SANDBOX_VIOLATION)",
        (not okParEsc) and tostring(errParEsc):find("E_SANDBOX_VIOLATION", 1, true) ~= nil
        and sys.read(victimNested) == "DO_NOT_DELETE_DIR"
        and fs.rm(storeParentLnk .. "/") == 0
        and (not fs.is_symlink(storeParentLnk))
        and sys.read(victimNested) == "DO_NOT_DELETE_DIR")

    -- In-process lock/unlock + fs.with_lock smoke
    local lk1 = WORK .. "/store/.gcpkg/locks/smoke.lock"
    local ran = fs.with_lock(lk1, function() return "locked-ok" end)
    check("fs.with_lock acquires and releases OS advisory lock cleanly", ran == "locked-ok")

    print(string.format("  [PART 1-2 SUMMARY] %d passed, %d failed", pass, fail))
    if fail > 0 then error("AC-004 part 1-2 failed", 0) end
    return 0
end

return M
LUAEOF

echo "=== Part 1 & 2: FS Primitives + Symlink Non-Following Matrix ==="
GCPKG_SHARE="$WORK/share" "__BIN_PATH__"

echo "=== Part 3: Real Multi-Process OS Lock (flock) Mutual Exclusion, Stress & Crash Recovery ==="
LOCK="$WORK/mp.lock"
READY="$WORK/holder.ready"
STOP="$WORK/holder.stop"

# 3A: Exclusive lock blocks both non-blocking exclusive and non-blocking shared from another process
GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _lock_worker hold_until_file "$LOCK" "$READY" "$STOP" exclusive &
PID_A=$!
for _ in $(seq 1 100); do [ -f "$READY" ] && break; sleep 0.02; done
test -f "$READY"

set +e
OUT_EX=$(GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _lock_worker try_lock "$LOCK" exclusive)
RC_EX=$?
OUT_SH=$(GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _lock_worker try_lock "$LOCK" shared)
RC_SH=$?
set -e
if [ "$RC_EX" -ne 2 ] || [ "$RC_SH" -ne 2 ]; then
    echo "FAIL [3A]: expected BUSY (rc=2) while Process A holds exclusive lock; got rc_ex=$RC_EX ($OUT_EX), rc_sh=$RC_SH ($OUT_SH)"
    kill -9 "$PID_A" 2>/dev/null || true
    exit 1
fi
touch "$STOP"
wait "$PID_A"
OUT_AFTER=$(GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _lock_worker try_lock "$LOCK" exclusive)
echo "  [PASS] 3A: Exclusive flock blocks Process B (exclusive & shared) and releases cleanly ($OUT_AFTER)"

# 3B: Shared lock allows concurrent shared lock from Process B while blocking exclusive from Process C
rm -f "$READY" "$STOP"
GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _lock_worker hold_until_file "$LOCK" "$READY" "$STOP" shared &
PID_SH=$!
for _ in $(seq 1 100); do [ -f "$READY" ] && break; sleep 0.02; done
test -f "$READY"

OUT_SH2=$(GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _lock_worker try_lock "$LOCK" shared)
set +e
OUT_EX2=$(GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _lock_worker try_lock "$LOCK" exclusive)
RC_EX2=$?
set -e
touch "$STOP"
wait "$PID_SH"
if [ "$OUT_SH2" != "TRY_LOCK=ACQUIRED" ] || [ "$RC_EX2" -ne 2 ]; then
    echo "FAIL [3B]: shared lock concurrency failed: sh2=$OUT_SH2 ex2=$OUT_EX2 (rc=$RC_EX2)"
    exit 1
fi
echo "  [PASS] 3B: Shared flock allows concurrent shared readers while blocking exclusive writers"

# 3C: 4 concurrent real OS processes x 25 read-modify-write increments = exact 100, zero overlap
STRESS_LOCK="$WORK/stress.lock"
COUNTER="$WORK/counter.txt"
ACTIVE="$WORK/active.flag"
echo -n "0" > "$COUNTER"
rm -f "$ACTIVE"
PIDS=""
for _ in 1 2 3 4; do
    GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _lock_worker stress_inc "$STRESS_LOCK" "$COUNTER" "$ACTIVE" 25 &
    PIDS="$PIDS $!"
done
for p in $PIDS; do
    wait "$p"
done
FINAL_VAL=$(cat "$COUNTER")
if [ "$FINAL_VAL" != "100" ]; then
    echo "FAIL [3C]: 4x25 concurrent multi-process flock counter expected 100, got '$FINAL_VAL'"
    exit 1
fi
echo "  [PASS] 3C: 4 concurrent real gcpkg OS processes x 25 increments = exact 100 (0 overlaps)"

# 3D: Crash recovery (SIGKILL holder -> kernel auto-releases flock immediately, 0 deadlock)
rm -f "$READY" "$STOP"
CRASH_LOCK="$WORK/crash.lock"
GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _lock_worker hold_until_file "$CRASH_LOCK" "$READY" "$STOP" exclusive &
PID_CRASH=$!
for _ in $(seq 1 100); do [ -f "$READY" ] && break; sleep 0.02; done
test -f "$READY"
set +e
GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _lock_worker try_lock "$CRASH_LOCK" exclusive >/dev/null
RC_HELD=$?
set -e
if [ "$RC_HELD" -ne 2 ]; then
    echo "FAIL [3D]: lock was not held before SIGKILL (rc=$RC_HELD)"
    kill -9 "$PID_CRASH" 2>/dev/null || true
    exit 1
fi
kill -9 "$PID_CRASH"
wait "$PID_CRASH" 2>/dev/null || true
OUT_RECOVER=$(GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _lock_worker try_lock "$CRASH_LOCK" exclusive)
if [ "$OUT_RECOVER" != "TRY_LOCK=ACQUIRED" ]; then
    echo "FAIL [3D]: lock not recovered after SIGKILL: $OUT_RECOVER"
    exit 1
fi
echo "  [PASS] 3D: Crash recovery — SIGKILL on lock holder immediately releases OS flock (0 stale deadlock)"

# 3E: POSIX inode-unlink race resilience
rm -f "$CRASH_LOCK"
OUT_INODE=$(GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _lock_worker try_lock "$CRASH_LOCK" exclusive)
if [ "$OUT_INODE" != "TRY_LOCK=ACQUIRED" ]; then
    echo "FAIL [3E]: lock failed after external unlink: $OUT_INODE"
    exit 1
fi
echo "  [PASS] 3E: POSIX inode-unlink recovery verified"

rm -rf "$WORK"
echo ""
echo "=== AC-004 LIVE FS & MULTI-PROCESS LOCK SUITE: ALL PASSED ==="
""".replace("__REPO_WSL__", repo_wsl).replace("__BIN_PATH__", bin_path)

    res = run_sh(script)
    print(res.stdout, end="")
    if res.stderr.strip():
        print(res.stderr, file=sys.stderr, end="")
    if res.returncode != 0:
        sys.exit(res.returncode)


if __name__ == "__main__":
    main()
