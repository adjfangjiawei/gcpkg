-- gcpkg.exec -- Pure microkernel process & byte-stream channel runner.
--
-- Microkernel contract:
--   - ZERO hardcoded platform/compiler/tool knowledge.
--   - Supports `clean_env = true` (zero host environ leak; empty PATH = 0 dirs).
--   - Captures stdout AND stderr separately (never discards stderr).
--   - Redacts URL credentials & registered secrets from all logs and errors.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local sandbox = require("gcpkg.sandbox")
local safety = require("gcpkg.safety")
local sys = gcpkg.sys
local M = {}

function M.redact(s)
    return sandbox.redact_secrets(s)
end

local function normalize(cmd)
    if type(cmd) == "string" then return { cmd } end
    local out = {}
    for i, v in ipairs(cmd or {}) do out[i] = tostring(v) end
    return out
end

local paths = require("gcpkg.paths")

local function resolve_in_path(prog, pathEnv, opts)
    if not prog or prog == "" then return "" end
    if prog:find("/", 1, true) or prog:find("\\", 1, true) then
        -- When `clean_env == true` and `allowed_exec_roots` is enforced, reject absolute paths
        -- outside declared dependency prefixes / build / staging roots (prevents `/usr/bin/curl` bypass!).
        if opts and opts.clean_env == true and type(opts.allowed_exec_roots) == "table" and not opts.allow_host_exec then
            local absP = util.isabs(prog) and paths.norm(prog) or paths.norm(util.join(opts.cwd or fs.cwd(), prog))
            local okRoot = false
            for _, r in ipairs(opts.allowed_exec_roots) do
                if type(r) == "string" and r ~= "" and paths.is_inside(absP, r) then
                    okRoot = true; break
                end
            end
            if not okRoot then
                return ""
            end
        end
        return prog
    end
    if not pathEnv or pathEnv == "" then
        return ""
    end
    local isWin = (util.path_sep() == ";")
    local suffixes = isWin and { "", ".exe", ".cmd", ".bat" } or { "" }
    for _, dir in ipairs(util.split_path_list(pathEnv)) do
        for _, ext in ipairs(suffixes) do
            local cand = util.join(dir, prog .. ext)
            if fs.is_executable(cand) then return cand end
        end
    end
    return ""
end

function M.run(cmd, opts)
    opts = opts or {}
    cmd = normalize(cmd)
    if #cmd == 0 then error("exec: empty command") end
    local effEnv = util.deepcopy(opts.env or {})
    local cleanEnv = (opts.clean_env == true)
    local searchPath = effEnv.PATH or (not cleanEnv and sys.getenv("PATH") or "")
    local resolved = resolve_in_path(cmd[1], searchPath, opts)
    if cleanEnv and resolved == "" then
        error("E_HOST_TOOL_FORBIDDEN: executable '" .. tostring(cmd[1])
              .. "' is not provided by any declared dependency in PATH")
    end
    safety.guard_exec(cmd, {
        resolved_prog = resolved ~= "" and resolved or cmd[1],
        clean_env = cleanEnv,
        allowed_exec_roots = opts.allowed_exec_roots,
        allow_host_mutate = opts.allow_host_mutate,
        cwd = opts.cwd,
    })
    if opts.log then
        local toolPath = resolved ~= "" and resolved or cmd[1]
        local cwdStr = opts.cwd and (" cwd=" .. tostring(opts.cwd)) or ""
        fs.append(opts.log, "[gcpkg:exec] tool=" .. toolPath .. cwdStr .. "\n")
        fs.append(opts.log, "+ " .. M.redact(table.concat(cmd, " ")) .. "\n")
    end
    local code = sys.exec({
        cmd = cmd,
        cwd = opts.cwd,
        env = effEnv,
        log = opts.log,
        quiet = opts.quiet,
        clean_env = cleanEnv,
        limits = opts.limits,
    })
    if code ~= 0 and opts.check ~= false then
        local extra = opts.log and ("\n  see log: " .. opts.log) or ""
        error("command failed (exit " .. tostring(code) .. "): " .. M.redact(table.concat(cmd, " ")) .. extra)
    end
    return code
end

function M.capture(cmd, opts)
    opts = opts or {}
    cmd = normalize(cmd)
    if #cmd == 0 then error("capture: empty command") end
    local effEnv = util.deepcopy(opts.env or {})
    local cleanEnv = (opts.clean_env == true)
    local searchPath = effEnv.PATH or (not cleanEnv and sys.getenv("PATH") or "")
    local resolved = resolve_in_path(cmd[1], searchPath, opts)
    if cleanEnv and resolved == "" then
        error("E_HOST_TOOL_FORBIDDEN: executable '" .. tostring(cmd[1])
              .. "' is not provided by any declared dependency in PATH")
    end
    safety.guard_exec(cmd, {
        resolved_prog = resolved ~= "" and resolved or cmd[1],
        clean_env = cleanEnv,
        allowed_exec_roots = opts.allowed_exec_roots,
        allow_host_mutate = opts.allow_host_mutate,
        cwd = opts.cwd,
    })
    local code, out, err = sys.capture({
        cmd = cmd,
        cwd = opts.cwd,
        env = effEnv,
        clean_env = cleanEnv,
        merge_stderr = opts.merge_stderr == true,
        limits = opts.limits,
    })
    return out or "", code, err or ""
end

-- Check if executable exists strictly within the supplied `env.PATH` (when `clean_env`
-- is true, NEVER inspects host PATH!).
function M.have(program, env, opts)
    if type(program) ~= "string" or program == "" then return false end
    local cleanEnv = (opts and opts.clean_env == true)
    local pathEnv = (type(env) == "table" and env.PATH) or (not cleanEnv and sys.getenv("PATH") or "")
    local r = resolve_in_path(program, pathEnv, opts)
    return r ~= "" and fs.is_executable(r)
end

-- Generic non-blocking byte-stream process channels.
function M.spawn_channel(cmd, opts)
    opts = opts or {}
    cmd = normalize(cmd)
    if #cmd == 0 then error("spawn_channel: empty command") end
    local effEnv = util.deepcopy(opts.env or {})
    local cleanEnv = (opts.clean_env == true)
    local searchPath = effEnv.PATH or (not cleanEnv and sys.getenv("PATH") or "")
    local resolved = resolve_in_path(cmd[1], searchPath, opts)
    if cleanEnv and resolved == "" then
        error("E_HOST_TOOL_FORBIDDEN: executable '" .. tostring(cmd[1])
              .. "' is not provided by any declared dependency in PATH")
    end
    safety.guard_exec(cmd, {
        resolved_prog = resolved ~= "" and resolved or cmd[1],
        clean_env = cleanEnv,
        allowed_exec_roots = opts.allowed_exec_roots,
        allow_host_mutate = opts.allow_host_mutate,
        cwd = opts.cwd,
    })
    return sys.spawn_channel({
        cmd = cmd,
        cwd = opts.cwd,
        env = effEnv,
        log = opts.log,
        quiet = opts.quiet,
        clean_env = cleanEnv,
        pipe_stdin = opts.pipe_stdin == true,
        pipe_stdout = opts.pipe_stdout == true,
        pipe_stderr = opts.pipe_stderr == true,
        pipe_ctrl = opts.pipe_ctrl == true,
        limits = opts.limits,
    })
end

local function chan_id(h)
    return type(h) == "table" and h.id or h
end

function M.channel_read(h, stream, maxBytes) return sys.channel_read(chan_id(h), stream or 1, maxBytes or 65536) end
function M.channel_write(h, data, stream) return sys.channel_write(chan_id(h), data, stream or 0) end
function M.channel_close(h, stream) return sys.channel_close(chan_id(h), stream or 0) end
function M.poll_channels(handles, timeoutMs, includeStdin)
    local ids = {}
    for i, h in ipairs(handles or {}) do ids[i] = chan_id(h) end
    return sys.poll_channels(ids, timeoutMs or 50, includeStdin == true)
end
function M.ctrl_has() return sys.ctrl_has and sys.ctrl_has() or false end
function M.ctrl_read(maxBytes) return sys.ctrl_read(maxBytes or 65536) end
function M.ctrl_write(data) return sys.ctrl_write(tostring(data or "")) end
function M.ctrl_poll(timeoutMs) return sys.ctrl_poll(timeoutMs or 50) end
function M.stdin_isatty() return sys.stdin_isatty and sys.stdin_isatty() or false end
function M.stdin_read(maxBytes) return sys.stdin_read(maxBytes or 65536) end
function M.poll_pid(h) return sys.poll_pid(chan_id(h)) end
function M.stop_pid(h, timeoutMs) return sys.stop_pid(chan_id(h), timeoutMs or 2000) end

return M
