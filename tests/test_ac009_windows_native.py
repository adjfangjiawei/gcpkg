#!/usr/bin/env python3
"""AC-009 Permanent Native Windows (MSVC & Clang-CL) Smoke & Contract Verification Suite.

Exercises the real native Windows `gcpkg.exe` binary (compiled with MSVC and/or Clang-CL)
strictly inside `F:\\SoftwareDevelop\\gcpkg\\gcpkgtest\\ac-tests\\`:
  1. CLI `help` + empty-store `list` (0 active plugins, Installed-Only activation)
  2. Multi-root `--ports "F:/...;F:/..."` (`path_sep == ";"`, never splits drive letters on `:`)
  3. All 5 frozen §9.4 `canonical_encode_v1` SHA-256 vectors on native Windows
  4. `sys.uname()`, `sys.path_sep()`, `sys.exe_path()`, `sys.nproc()`, `sys.pid()`
  5. `CreateProcessW` + `clean_env = true` + empty `PATH` (zero host PATH bleed) + stdout/stderr split
  6. `spawnChannel` non-blocking pipe read/write/poll_channels + piped `stdin_read` (Boundary #81)
  7. `LockFileEx` real 2-process exclusive lock contention
  8. Permanent single-file full-path executable allowlist (`FATAL [E_UNREGISTERED_EXECUTABLE]` abort)
  9. `--formal-test` Win32 JobObject (`ActiveProcessLimit=1`) guard + real command `list --formal-test`
  10. Real native Windows empty-store plugin installation (`plugins/binfmt/pe`) + `verify --full`
"""
from __future__ import annotations

import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

REPO = pathlib.Path(__file__).resolve().parents[1]
TEST_BASE = pathlib.Path(r"F:\SoftwareDevelop\gcpkg\gcpkgtest\ac-tests")
BINARIES = [
    ("msvc", pathlib.Path(r"F:\SoftwareDevelop\gcpkg\gcpkgtest\build-win\msvc\bin\gcpkg.exe")),
    ("clang-cl", pathlib.Path(r"F:\SoftwareDevelop\gcpkg\gcpkgtest\build-win\clang-cl\bin\gcpkg.exe")),
]


def run_bin(exe: pathlib.Path, args: list[str], env: dict[str, str] | None = None,
            stdin_data: bytes | None = None, timeout: int = 60) -> subprocess.CompletedProcess:
    full_env = os.environ.copy()
    if env:
        full_env.update(env)
    return subprocess.run(
        [str(exe)] + args,
        input=stdin_data,
        capture_output=True,
        env=full_env,
        timeout=timeout,
    )


def test_one_binary(label: str, exe: pathlib.Path) -> tuple[int, int]:
    passed = 0
    failed = 0

    def check(name: str, ok: bool, detail: str = "") -> None:
        nonlocal passed, failed
        tag = f"[{label}] {name}"
        if ok:
            passed += 1
            print(f"[PASS] {tag}" + (f" ({detail})" if detail else ""))
        else:
            failed += 1
            print(f"[FAIL] {tag}" + (f": {detail}" if detail else ""))

    check("T01_binary_exists", exe.is_file(), str(exe))
    if not exe.is_file():
        return passed, failed

    TEST_BASE.mkdir(parents=True, exist_ok=True)
    work = pathlib.Path(tempfile.mkdtemp(prefix=f"ac009_{label}_", dir=str(TEST_BASE)))
    try:
        store = work / "store"
        store.mkdir(parents=True, exist_ok=True)

        # T02: CLI help + empty-store list
        r_help = run_bin(exe, ["help"])
        out_help = r_help.stdout.decode("utf-8", errors="replace") + r_help.stderr.decode("utf-8", errors="replace")
        check("T02_cli_help", r_help.returncode == 0 and "gcpkg" in out_help.lower(), f"rc={r_help.returncode}")

        r_list = run_bin(exe, ["list", "--store", str(store)])
        out_list = r_list.stdout.decode("utf-8", errors="replace") + r_list.stderr.decode("utf-8", errors="replace")
        check("T03_empty_store_list", r_list.returncode == 0, f"rc={r_list.returncode}")

        # T04: Drive-letter safe semicolon --ports parsing + real Tier-0 plugin install on native Windows!
        ports_arg = f"{(REPO / 'plugins').as_posix()};{(REPO / 'sys-ports').as_posix()};{(REPO / 'ports').as_posix()}"
        r_inst = run_bin(exe, ["install", "--store", str(store), "--ports", ports_arg, "plugins/binfmt/pe"])
        out_inst = r_inst.stdout.decode("utf-8", errors="replace") + r_inst.stderr.decode("utf-8", errors="replace")
        check("T04_windows_real_plugin_install_and_semicolon_ports",
              r_inst.returncode == 0 and (store / "manifest").is_dir() and any((store / "manifest").glob("*.json")),
              f"rc={r_inst.returncode} | {out_inst.strip()[-200:]}")

        r_ver = run_bin(exe, ["verify", "--full", "--store", str(store)])
        out_ver = r_ver.stdout.decode("utf-8", errors="replace") + r_ver.stderr.decode("utf-8", errors="replace")
        check("T05_windows_verify_full", r_ver.returncode == 0, f"rc={r_ver.returncode} | {out_ver.strip()[-160:]}")

        # T06: Real `--formal-test` on native Windows (JobObject ActiveProcessLimit=1)
        r_ft = run_bin(exe, ["list", "--formal-test", "--store", str(store)])
        out_ft = r_ft.stdout.decode("utf-8", errors="replace") + r_ft.stderr.decode("utf-8", errors="replace")
        check("T06_windows_formal_test_cli", r_ft.returncode == 0, f"rc={r_ft.returncode} | {out_ft.strip()[-160:]}")

        # Build custom Lua microkernel driver to test all low-level Win32 primitives directly inside gcpkg.exe
        share_dir = work / "share"
        shutil.copytree(REPO / "lua" / "gcpkg", share_dir / "lua" / "gcpkg")
        cmd_exe = os.environ.get("COMSPEC", r"C:\Windows\System32\cmd.exe")
        whoami_exe = r"C:\Windows\System32\whoami.exe"
        driver = r'''
local M = {}
function M.run(args)
    local mode = args[1] or "core"
    local sys = gcpkg.sys
    if mode == "core" then
        -- 1. Host facts & path_sep
        local u = sys.uname()
        assert(u.sysname == "Windows", "expected sysname=Windows, got " .. tostring(u.sysname))
        assert(sys.os() == "windows", "expected sys.os()==windows, got " .. tostring(sys.os()))
        assert(sys.path_sep() == ";", "expected path_sep=';', got " .. tostring(sys.path_sep()))
        assert(sys.exe():lower():match("gcpkg%.exe$"), "exe mismatch: " .. tostring(sys.exe()))
        assert(sys.nproc() >= 1 and sys.pid() > 0, "bad nproc/pid")

        -- 2. All 5 frozen §9.4 canonical_encode_v1 SHA-256 vectors
        local vectors = {
            { "empty_obj", "gcpkg.slot.v1", {}, "8d317b134ad3a77e6b3c5618b5fd3ba6f40edfe5fc59eccfc579b0ffda0b3b84" },
            { "empty_arr", "gcpkg.slot.v1", sys.empty_array(), "4b393aeda5b3d9a7d03739f2dc2bfc3f15bacd8c6cd05ea78fb4a8a566a999e6" },
            { "scalar_distinction", "gcpkg.slot.v1", { sys.json_null, false, 0, "0", "" }, "76dc5b674c19a642fd845d7284b37ce4cbabd495f328c6b9c0dcd4ef64f7aa30" },
            { "sorted_map_ordered_args", "gcpkg.slot.v1", { z = 1, a = { "-O2", "-D_FOO" } }, "a31e35a35cdef00f316ad62d0f0e7ac59ffe667ba9449abf87494b356a33ca64" },
            { "definition_v1", "gcpkg.definition.v1", {
                schema = 2, id = "ports/demo", ver = "1.0.0",
                files = { { "ports/demo/build.lua", "file", false, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" } },
            }, "66168f66109381580608b4ab2d7c52d2554f157583c01567ee532fedd214a1ff" },
        }
        for _, v in ipairs(vectors) do
            local got = sys.canonical_hash_v1(v[2], v[3])
            assert(got == v[4], "vector " .. v[1] .. " mismatch: " .. tostring(got))
        end

        -- 3. CreateProcessW + clean_env + stdout/stderr separation
        local cmdBin = assert(os.getenv("AC009_CMD_EXE"))
        local okReg, regErr = sys.register_allowed_exec(cmdBin, "system", "ac009")
        assert(okReg, "register_allowed_exec failed: " .. tostring(regErr))
        local rc, out, err = sys.capture({
            cmd = { cmdBin, "/c", "echo WIN_OUT_OK& echo WIN_ERR_OK 1>&2" },
            clean_env = true,
            env = { SYSTEMROOT = os.getenv("SYSTEMROOT") or "C:\\Windows" },
        })
        assert(rc == 0, "cmd capture rc=" .. tostring(rc) .. " err=" .. tostring(err))
        assert(out:find("WIN_OUT_OK", 1, true), "missing stdout: " .. tostring(out))
        assert(err:find("WIN_ERR_OK", 1, true), "missing stderr: " .. tostring(err))

        -- 4. spawnChannel non-blocking pipe I/O + poll_channels
        local ch = sys.spawn_channel({
            cmd = { cmdBin, "/c", "echo CHAN_LINE_1& echo CHAN_LINE_2" },
            clean_env = true,
            env = { SYSTEMROOT = os.getenv("SYSTEMROOT") or "C:\\Windows" },
            pipe_stdout = true,
            pipe_stderr = true,
        })
        assert(ch and ch.id and ch.id > 0, "spawn_channel failed")
        local buf = {}
        for _ = 1, 200 do
            sys.poll_channels({ ch.id }, 50)
            local chunk, eof = sys.channel_read(ch.id, 1, 4096)
            if chunk and #chunk > 0 then buf[#buf + 1] = chunk end
            local running = sys.poll_pid(ch.id)
            if not running and (eof == true or chunk == nil) then break end
        end
        local joined = table.concat(buf)
        assert(joined:find("CHAN_LINE_1", 1, true) and joined:find("CHAN_LINE_2", 1, true),
            "channel stdout incomplete: " .. joined)
        sys.stop_pid(ch.id, 100)

        -- 5. Piped stdin_read (Boundary #81 Win32 lazy stdin reader thread)
        local inChunks = {}
        for _ = 1, 50 do
            local _, stdinReady = sys.poll_channels({}, 40, true)
            local s, eof = sys.stdin_read(4096)
            if s and #s > 0 then inChunks[#inChunks + 1] = s end
            if eof == true or s == nil then break end
            if not stdinReady and #inChunks > 0 then break end
        end
        local gotIn = table.concat(inChunks)
        assert(gotIn:find("WIN_STDIN_PAYLOAD", 1, true), "stdin_read mismatch: " .. tostring(gotIn))

        print("WIN_CORE_ALL_OK")
        return 0
    elseif mode == "lock_hold" then
        local lockPath = assert(os.getenv("AC009_LOCK_PATH"))
        local readyPath = assert(os.getenv("AC009_LOCK_READY"))
        local lid = sys.lock_file(lockPath, true, true)
        assert(lid and lid > 0, "lock_hold failed")
        sys.write(readyPath, "LOCK_HELD")
        sys.sleep_ms(1200)
        sys.unlock_file(lid)
        return 0
    elseif mode == "lock_try" then
        local lockPath = assert(os.getenv("AC009_LOCK_PATH"))
        local lid = sys.lock_file(lockPath, true, false)
        if lid then
            sys.unlock_file(lid)
            print("LOCK_ACQUIRED")
            return 0
        else
            print("LOCK_CONTENDED")
            return 2
        end
    elseif mode == "unregistered_exec" then
        local bad = assert(os.getenv("AC009_BAD_EXE"))
        sys.capture({ cmd = { bad }, clean_env = true })
        return 0
    elseif mode == "formal_guard" then
        sys.lock_formal_mode()
        local st = sys.formal_kernel_guard()
        print("GUARD_STATUS=" .. tostring(st))
        local cmdBin = assert(os.getenv("AC009_CMD_EXE"))
        sys.register_allowed_exec(cmdBin, "system", "ac009")
        sys.capture({ cmd = { cmdBin, "/c", "echo SHOULD_ABORT" }, clean_env = true })
        return 0
    end
    return 1
end
return M
'''
        (share_dir / "lua" / "main.lua").write_text(driver, encoding="utf-8")

        ready_file = work / "lock.ready"
        base_env = {
            "GCPKG_SHARE": str(share_dir),
            "AC009_CMD_EXE": cmd_exe,
            "AC009_BAD_EXE": whoami_exe,
            "AC009_LOCK_PATH": str(work / "test.lock"),
            "AC009_LOCK_READY": str(ready_file),
        }

        # T07: Core Win32 primitives (uname, 5 frozen vectors, CreateProcessW, spawnChannel, stdin_read)
        r_core = run_bin(exe, ["core"], env=base_env, stdin_data=b"WIN_STDIN_PAYLOAD\n")
        out_core = r_core.stdout.decode("utf-8", errors="replace") + r_core.stderr.decode("utf-8", errors="replace")
        check("T07_win32_core_vectors_proc_channel_stdin",
              r_core.returncode == 0 and "WIN_CORE_ALL_OK" in out_core,
              f"rc={r_core.returncode} | {out_core.strip()[-200:]}")

        # T08: Real 2-process Win32 LockFileEx contention
        import time
        holder = subprocess.Popen(
            [str(exe), "lock_hold"],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            env={**os.environ, **base_env},
        )
        try:
            deadline = time.time() + 5.0
            while not ready_file.is_file() and time.time() < deadline and holder.poll() is None:
                time.sleep(0.02)
            ready = ready_file.read_text(encoding="utf-8") if ready_file.is_file() else ""
            r_try1 = run_bin(exe, ["lock_try"], env=base_env)
            out_try1 = r_try1.stdout.decode("utf-8", errors="replace")
            holder.wait(timeout=10)
            r_try2 = run_bin(exe, ["lock_try"], env=base_env)
            out_try2 = r_try2.stdout.decode("utf-8", errors="replace")
            check("T08_win32_lockfileex_two_process_mutex",
                  "LOCK_HELD" in ready and r_try1.returncode == 2 and "LOCK_CONTENDED" in out_try1
                  and r_try2.returncode == 0 and "LOCK_ACQUIRED" in out_try2,
                  f"ready={ready!r} try1=({r_try1.returncode},{out_try1.strip()}) try2=({r_try2.returncode},{out_try2.strip()})")
        finally:
            if holder.poll() is None:
                holder.kill()
                holder.wait()

        # T09: Unregistered executable hard abort on native Windows
        r_unreg = run_bin(exe, ["unregistered_exec"], env=base_env)
        out_unreg = r_unreg.stdout.decode("utf-8", errors="replace") + r_unreg.stderr.decode("utf-8", errors="replace")
        check("T09_win32_unregistered_exec_hard_abort",
              r_unreg.returncode != 0 and "FATAL [E_UNREGISTERED_EXECUTABLE]" in out_unreg,
              f"rc={r_unreg.returncode}")

        # T10: Formal mode JobObject ActiveProcessLimit=1 + hard abort on real spawn
        r_fg = run_bin(exe, ["formal_guard"], env=base_env)
        out_fg = r_fg.stdout.decode("utf-8", errors="replace") + r_fg.stderr.decode("utf-8", errors="replace")
        check("T10_win32_formal_jobobject_hard_abort",
              r_fg.returncode != 0 and "FATAL [E_FORMAL_REAL_PROCESS_FORBIDDEN]" in out_fg
              and "GUARD_STATUS=" in out_fg and "SHOULD_ABORT" not in out_fg,
              f"rc={r_fg.returncode} | {out_fg.strip()[:180]}")

    finally:
        shutil.rmtree(work, ignore_errors=True)

    return passed, failed


def main() -> int:
    total_p, total_f = 0, 0
    for label, exe in BINARIES:
        p, f = test_one_binary(label, exe)
        total_p += p
        total_f += f
    print(f"\nSUMMARY (AC-009 Native Windows MSVC + Clang-CL): {total_p} passed, {total_f} failed")
    return 0 if total_f == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
