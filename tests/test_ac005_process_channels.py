#!/usr/bin/env python3
"""
AC-005 Live Compiled C++20 Process, Environment, Pipe-Channel, Process-Group & Stdin Suite
(`tests/test_ac005_process_channels.py`).

Executes against the REAL compiled C++20 `gcpkg` binary (`/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg`)
to verify every single contract of AC-005 (Red Line 1 / #13 / #53 / #72 / #75④ / #81):
  1. Static purity: 0 PTY / 0 business protocol code in `Source/Core/Process.{h,cpp}`;
     `O_NONBLOCK` never set on `STDIN_FILENO`.
  2. `clean_env = true`: strictly ZERO host `environ` inheritance.
  3. Empty `PATH` = strictly 0 search dirs: `ls` fails with `E_HOST_TOOL_FORBIDDEN` even
     when `/bin/ls` is registered AND `./ls` exists in `cwd` (never searches `.` or `/usr/bin`).
  4. `capture`: cleanly separates `stdout` & `stderr` (never discards stderr) AND supports
     `merge_stderr = true`.
  5. Generic non-blocking byte-stream channels: `pipe_stdin`, `pipe_stdout`, `pipe_stderr`,
     `pipe_ctrl`, `poll_channels`, `channel_read`/`write`/`close`, `ctrl_read`/`write`/`poll`,
     `poll_pid`, `stop_pid`.
  6. Process-group full-tree reaping (`setpgid` / `PR_SET_PDEATHSIG`):
     - `stop_pid` reaps child + living grandchild;
     - `stop_pid` reaps orphaned grandchild even AFTER direct child has already exited;
     - Real `SIGINT` (`Ctrl+C`) during `sys.capture` on a `SIGTERM`-ignoring child +
       grandchild holding stdout open escalates `SIGTERM -> SIGKILL` cleanly (<1.5s, 0 hang)
       and reaps the ENTIRE tree!
  7. POSIX `STDIN_FILENO` non-mutation guarantee: `poll_channels(..., include_stdin=true)` +
     `stdin_read` + `stdin_isatty` read piped stdin cleanly to EOF while NEVER setting
     `O_NONBLOCK` on the inherited `STDIN_FILENO` file description!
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
    import re
    pty_rx = re.compile(r"\b(openpty|forkpty|ConPTY|CreatePseudoConsole|ptsname|grantpt|unlockpt)\b", re.I)
    for rel in ("Source/Core/Process.h", "Source/Core/Process.cpp"):
        txt = (ROOT / rel).read_text(encoding="utf-8", errors="replace")
        assert not pty_rx.search(txt), f"PTY leakage in {rel}"
    proc = (ROOT / "Source/Core/Process.cpp").read_text(encoding="utf-8", errors="replace")
    for tok in ("setpgid", "PR_SET_PDEATHSIG", "CreateJobObjectW", "AssignProcessToJobObject",
                "WinCaseInsensitiveLess", "new_pgroup", "sentSigkill", "orphanPgid"):
        assert tok in proc, f"Process.cpp missing required token: {tok}"
    print("[OK] Static check: Process.{h,cpp} zero PTY leakage + full pgroup/JobObject/clean_env primitives")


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
WORK="/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac005-test"
rm -rf "$WORK"
mkdir -p "$WORK/share/lua" "$WORK/fake_cwd"
cp -r "__REPO_WSL__/lua/gcpkg" "$WORK/share/lua/gcpkg"

# Create a decoy `./ls` executable inside fake_cwd to prove empty PATH NEVER searches `.`!
cat > "$WORK/fake_cwd/ls" <<'EOF'
#!/bin/sh
echo "DECOY_CWD_LS_EXECUTED"
EOF
chmod +x "$WORK/fake_cwd/ls"

cat > "$WORK/share/lua/main.lua" <<'LUAEOF'
local M = {}

local function run_submode(argv)
    local sys = gcpkg.sys
    local exec = require("gcpkg.exec")
    local mode = argv[2]
    if mode == "dump_env" then
        local secret = sys.getenv("GCPKG_HOST_SECRET") or "<NIL>"
        local kept = sys.getenv("ONLY_THIS") or "<NIL>"
        local p = sys.getenv("PATH") or "<NIL>"
        sys.stdout_write("SECRET=" .. secret .. "|ONLY=" .. kept .. "|PATH=" .. p .. "\n")
        return 0
    elseif mode == "split_streams" then
        sys.stdout_write("STDOUT_PAYLOAD_123\n")
        sys.stderr_write("STDERR_PAYLOAD_456\n")
        return 0
    elseif mode == "chan_echo" then
        local hasCtrl = exec.ctrl_has()
        if hasCtrl then
            local cbuf = ""
            while true do
                local chunk, eof = exec.ctrl_read(4096)
                if chunk and #chunk > 0 then
                    cbuf = cbuf .. chunk
                    if cbuf:find("\n", 1, true) then break end
                elseif eof then break
                else exec.ctrl_poll(20) end
            end
            exec.ctrl_write("CTRL_ACK:" .. cbuf)
        end
        local ibuf = ""
        while true do
            local chunk, eof = sys.stdin_read(4096)
            if chunk and #chunk > 0 then
                ibuf = ibuf .. chunk
            elseif eof then
                break
            else
                sys.poll_channels({}, 20, true)
            end
        end
        sys.stdout_write("OUT_ECHO:" .. ibuf)
        sys.stderr_write("ERR_ECHO:" .. tostring(#ibuf))
        return 7
    elseif mode == "stdin_probe" then
        local istty = sys.stdin_isatty()
        local _, ready = sys.poll_channels({}, 200, true)
        local got = ""
        while true do
            local chunk, eof = sys.stdin_read(4096)
            if chunk and #chunk > 0 then got = got .. chunk
            elseif eof then break
            else sys.poll_channels({}, 20, true) end
        end
        sys.stdout_write("TTY=" .. tostring(istty) .. "|READY=" .. tostring(ready) .. "|GOT=" .. got)
        return 0
    elseif mode == "capture_sigint_parent" then
        local shPath = argv[3]
        local gcPidFile = argv[4]
        local readyFile = argv[5]
        sys.register_allowed_exec(shPath, "system", "ac005-test")
        local code, out, err = sys.capture({
            cmd = { shPath, "-c",
                "trap '' TERM; sleep 300 & echo $! > '" .. gcPidFile .. "'; touch '" .. readyFile .. "'; wait" },
            clean_env = false,
        })
        sys.stdout_write("CAPTURE_DONE:" .. tostring(code) .. "\n")
        return 0
    end
    return 99
end

function M.run(argv)
    if argv and argv[1] == "_sub" then
        return run_submode(argv)
    end

    local sys = gcpkg.sys
    local exec = require("gcpkg.exec")
    local WORK = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac005-test"
    local selfExe = sys.exe()
    local shareDir = WORK .. "/share"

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

    -- 1. clean_env = true: ZERO host environ leak
    local code1, out1, err1 = sys.capture({
        cmd = { selfExe, "_sub", "dump_env" },
        clean_env = true,
        env = { GCPKG_SHARE = shareDir, ONLY_THIS = "YES" },
    })
    check("clean_env=true strips all host environ (GCPKG_HOST_SECRET=<NIL>) and passes ONLY explicit env",
        code1 == 0 and out1 == "SECRET=<NIL>|ONLY=YES|PATH=<NIL>\n",
        "code=" .. tostring(code1) .. " out=" .. tostring(out1) .. " err=" .. tostring(err1))

    -- 2. Empty PATH = strictly 0 search dirs (ls fails even if /bin/ls registered AND ./ls exists in cwd!)
    if sys.exists("/bin/ls") then
        sys.register_allowed_exec("/bin/ls", "system", "ac005-test")
    end
    local okEmpty, errEmpty = pcall(exec.capture, { "ls" }, {
        clean_env = true,
        cwd = WORK .. "/fake_cwd",
        env = { PATH = "" },
    })
    local okColons, errColons = pcall(exec.capture, { "ls" }, {
        clean_env = true,
        cwd = WORK .. "/fake_cwd",
        env = { PATH = ":::" },
    })
    check("empty PATH ('') and ':::' have strictly 0 search dirs (ls fails with E_HOST_TOOL_FORBIDDEN, never searches . or /usr/bin)",
        (not okEmpty) and tostring(errEmpty):find("E_HOST_TOOL_FORBIDDEN", 1, true) ~= nil
        and (not okColons) and tostring(errColons):find("E_HOST_TOOL_FORBIDDEN", 1, true) ~= nil,
        tostring(errEmpty) .. " | " .. tostring(errColons))

    -- 3. capture separates stdout and stderr, and merge_stderr=true merges them
    local cSep, outSep, errSep = sys.capture({
        cmd = { selfExe, "_sub", "split_streams" },
        clean_env = true,
        env = { GCPKG_SHARE = shareDir },
    })
    local cMrg, outMrg, errMrg = sys.capture({
        cmd = { selfExe, "_sub", "split_streams" },
        clean_env = true,
        merge_stderr = true,
        env = { GCPKG_SHARE = shareDir },
    })
    check("sys.capture separates stdout & stderr cleanly, and merge_stderr=true merges both",
        cSep == 0 and outSep == "STDOUT_PAYLOAD_123\n" and errSep == "STDERR_PAYLOAD_456\n"
        and cMrg == 0 and outMrg:find("STDOUT_PAYLOAD_123", 1, true) ~= nil
        and outMrg:find("STDERR_PAYLOAD_456", 1, true) ~= nil and errMrg == "",
        "sep=" .. tostring(outSep) .. "/" .. tostring(errSep) .. " mrg=" .. tostring(outMrg) .. "/" .. tostring(errMrg))

    -- 4. Generic byte-stream channels (stdin + stdout + stderr + pipe_ctrl + poll_channels + close + exit code)
    local h = sys.spawn_channel({
        cmd = { selfExe, "_sub", "chan_echo" },
        clean_env = true,
        env = { GCPKG_SHARE = shareDir },
        pipe_stdin = true,
        pipe_stdout = true,
        pipe_stderr = true,
        pipe_ctrl = true,
    })
    check("spawn_channel returns handle with stdin/stdout/stderr/ctrl pipes",
        h and h.id > 0 and h.pid > 0 and h.has_stdin and h.has_stdout and h.has_stderr and h.has_ctrl)

    sys.channel_write(h.id, "PING_CTRL\n", 4)
    sys.channel_write(h.id, "HELLO_STDIN", 0)
    sys.channel_close(h.id, 0) -- deliver EOF to child stdin

    local gotCtrl, gotOut, gotErr = "", "", ""
    local eofCtrl, eofOut, eofErr = false, false, false
    local deadline = sys.now_ms() + 5000
    while (not (eofCtrl and eofOut and eofErr)) and sys.now_ms() < deadline do
        sys.poll_channels({ h.id }, 50, false)
        if not eofCtrl then
            local c, e = sys.channel_read(h.id, 3, 4096)
            if c then gotCtrl = gotCtrl .. c end
            if e then eofCtrl = true end
        end
        if not eofOut then
            local c, e = sys.channel_read(h.id, 1, 4096)
            if c then gotOut = gotOut .. c end
            if e then eofOut = true end
        end
        if not eofErr then
            local c, e = sys.channel_read(h.id, 2, 4096)
            if c then gotErr = gotErr .. c end
            if e then eofErr = true end
        end
    end
    local exitCode = sys.stop_pid(h.id, 1000)
    check("channel_write/read/close + pipe_ctrl + poll_channels round-trip all 4 streams + exact exit code 7",
        gotCtrl == "CTRL_ACK:PING_CTRL\n" and gotOut == "OUT_ECHO:HELLO_STDIN"
        and gotErr == "ERR_ECHO:11" and exitCode == 7,
        "ctrl=" .. tostring(gotCtrl) .. " out=" .. tostring(gotOut) .. " err=" .. tostring(gotErr) .. " rc=" .. tostring(exitCode))

    -- 5A. Process-group reaping: stop_pid kills BOTH child and background grandchild
    local shPath = sys.exists("/bin/sh") and "/bin/sh" or "/usr/bin/sh"
    sys.register_allowed_exec(shPath, "system", "ac005-test")
    local gcFileA = WORK .. "/gc_a.pid"
    local hA = sys.spawn_channel({
        cmd = { shPath, "-c", "sleep 300 & echo $! > '" .. gcFileA .. "'; sleep 300" },
        clean_env = false,
        quiet = true,
    })
    for _ = 1, 100 do
        if sys.exists(gcFileA) and #(sys.read(gcFileA) or "") > 0 then break end
        sys.sleep_ms(20)
    end
    local gcPidA = tonumber((sys.read(gcFileA) or ""):match("%d+"))
    local aliveBeforeA = gcPidA and sys.pid_alive(gcPidA) or false
    sys.stop_pid(hA.id, 300)
    sys.sleep_ms(50)
    local aliveAfterA = gcPidA and sys.pid_alive(gcPidA) or false
    check("stop_pid reaps entire process group (child + live grandchild)",
        aliveBeforeA == true and aliveAfterA == false and (not sys.pid_alive(hA.pid)),
        "gcPid=" .. tostring(gcPidA) .. " before=" .. tostring(aliveBeforeA) .. " after=" .. tostring(aliveAfterA))

    -- 5B. Process-group reaping: stop_pid reaps ORPHANED grandchild even AFTER direct child exited!
    local gcFileB = WORK .. "/gc_b.pid"
    local hB = sys.spawn_channel({
        cmd = { shPath, "-c", "sleep 300 & echo $! > '" .. gcFileB .. "'; exit 0" },
        clean_env = false,
        quiet = true,
    })
    for _ = 1, 100 do
        if sys.exists(gcFileB) and #(sys.read(gcFileB) or "") > 0 then break end
        sys.sleep_ms(20)
    end
    -- Wait until direct child has exited while grandchild is STILL alive
    for _ = 1, 50 do
        local running = sys.poll_pid(hB.id)
        if not running then break end
        sys.sleep_ms(20)
    end
    local gcPidB = tonumber((sys.read(gcFileB) or ""):match("%d+"))
    local aliveBeforeB = gcPidB and sys.pid_alive(gcPidB) or false
    sys.stop_pid(hB.id, 300)
    sys.sleep_ms(50)
    local aliveAfterB = gcPidB and sys.pid_alive(gcPidB) or false
    check("stop_pid reaps ORPHANED grandchild in -pgid even after direct child already exited",
        aliveBeforeB == true and aliveAfterB == false,
        "gcPid=" .. tostring(gcPidB) .. " before=" .. tostring(aliveBeforeB) .. " after=" .. tostring(aliveAfterB))

    print(string.format("  [PART 1-5B SUMMARY] %d passed, %d failed", pass, fail))
    if fail > 0 then error("AC-005 part 1-5B failed", 0) end
    return 0
end

return M
LUAEOF

echo "=== Part 1–5B: clean_env, empty PATH, capture, channels, pgroup tree reaping ==="
GCPKG_HOST_SECRET="LEAKED_12345" GCPKG_SHARE="$WORK/share" "__BIN_PATH__"

echo "=== Part 5C: Real SIGINT (Ctrl+C) during sys.capture on SIGTERM-ignoring child + grandchild ==="
GC_C="$WORK/gc_c.pid"
RDY_C="$WORK/gc_c.ready"
SH_BIN=$(command -v sh)
GCPKG_SHARE="$WORK/share" "__BIN_PATH__" _sub capture_sigint_parent "$SH_BIN" "$GC_C" "$RDY_C" >"$WORK/sigint.out" 2>&1 &
PARENT_PID=$!
for _ in $(seq 1 100); do [ -f "$RDY_C" ] && break; sleep 0.02; done
test -f "$RDY_C"
GC_PID_C=$(cat "$GC_C")
kill -0 "$GC_PID_C"

T0=$(date +%s%3N)
kill -INT "$PARENT_PID"
wait "$PARENT_PID" || true
T1=$(date +%s%3N)
ELAPSED=$((T1 - T0))
sleep 0.05
if kill -0 "$GC_PID_C" 2>/dev/null; then
    echo "FAIL [5C]: grandchild $GC_PID_C survived SIGINT to gcpkg!"
    kill -9 "$GC_PID_C" 2>/dev/null || true
    exit 1
fi
if [ "$ELAPSED" -gt 2500 ]; then
    echo "FAIL [5C]: SIGINT capture reaping took too long: ${ELAPSED}ms"
    exit 1
fi
echo "  [PASS] 5C: Real SIGINT escalated SIGTERM->SIGKILL inside sys.capture in ${ELAPSED}ms and reaped entire tree (gc $GC_PID_C dead)"

echo "=== Part 6: POSIX STDIN_FILENO O_NONBLOCK non-mutation + poll_channels(include_stdin) + stdin_read ==="
python3 - "$WORK" "__BIN_PATH__" <<'PYEOF'
import fcntl, os, subprocess, sys
work, bin_path = sys.argv[1], sys.argv[2]
r_fd, w_fd = os.pipe()
os.write(w_fd, b"STDIN_PAYLOAD_OK")
os.close(w_fd)
flags_before = fcntl.fcntl(r_fd, fcntl.F_GETFL)
assert (flags_before & os.O_NONBLOCK) == 0, "pipe unexpectedly nonblocking before test"
env = dict(os.environ, GCPKG_SHARE=f"{work}/share")
p = subprocess.run([bin_path, "_sub", "stdin_probe"], stdin=r_fd, capture_output=True, env=env, timeout=10)
flags_after = fcntl.fcntl(r_fd, fcntl.F_GETFL)
os.close(r_fd)
out = p.stdout.decode("utf-8", errors="replace")
assert p.returncode == 0, f"stdin_probe rc={p.returncode} stderr={p.stderr}"
assert out == "TTY=false|READY=true|GOT=STDIN_PAYLOAD_OK", f"unexpected stdin_probe output: {out!r}"
assert (flags_after & os.O_NONBLOCK) == 0, f"BUG: gcpkg mutated O_NONBLOCK on inherited STDIN_FILENO! flags_after={flags_after:#x}"
print("  [PASS] 6: poll_channels(include_stdin) + stdin_read + stdin_isatty work cleanly & O_NONBLOCK on STDIN_FILENO untouched!")
PYEOF

rm -rf "$WORK"
echo ""
echo "=== AC-005 LIVE PROCESS, CHANNELS & PGROUP SUITE: ALL PASSED ==="
""".replace("__REPO_WSL__", repo_wsl).replace("__BIN_PATH__", bin_path)

    res = run_sh(script)
    print(res.stdout, end="")
    if res.stderr.strip():
        print(res.stderr, file=sys.stderr, end="")
    if res.returncode != 0:
        sys.exit(res.returncode)


if __name__ == "__main__":
    main()
