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
local trace = require("gcpkg.trace")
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

-- Full-path Registered Executable Allowlist API (backed by C++20 Process.cpp hard-abort gate)
local luaAllowedMirror = {}
local luaAllowlistEnforced = false
local registeredManifestKeys = {}

function M.register_allowed_exec(fullPath, source, owner)
    local p = tostring(fullPath or "")
    if p == "" or not util.isabs(p) then
        error("E_EXEC_ALLOWLIST_REQUIRES_FULL_PATH: must register absolute full path, not bare command name ('" .. p .. "')")
    end
    if p:find("*", 1, true) or p:find("?", 1, true) then
        error("E_EXEC_ALLOWLIST_WILDCARD_FORBIDDEN: wildcard executable registration is strictly forbidden ('" .. p .. "')")
    end
    local last = p:sub(-1)
    if last == "/" or last == "\\" or fs.isdir(p) then
        error("E_EXEC_ALLOWLIST_DIR_FORBIDDEN: registering a directory is strictly forbidden; single-file full-path whitelist only ('" .. p .. "')")
    end
    local norm = paths.norm(p)
    luaAllowedMirror[norm] = { path = norm, canonical_path = norm, source = tostring(source or "store"), owner = tostring(owner or "unknown") }
    if sys and type(sys.register_allowed_exec) == "function" then
        sys.register_allowed_exec(norm, tostring(source or "store"), tostring(owner or "unknown"))
    end
    return norm
end

function M.clear_allowed_exec()
    luaAllowedMirror = {}
    registeredManifestKeys = {}
    if sys and type(sys.clear_allowed_exec) == "function" then
        sys.clear_allowed_exec()
    end
end

function M.set_allowlist_enforced(enabled)
    luaAllowlistEnforced = (enabled == true)
    if sys and type(sys.set_exec_allowlist_enforced) == "function" then
        sys.set_exec_allowlist_enforced(luaAllowlistEnforced)
    end
end

function M.is_allowlist_enforced()
    if sys and type(sys.is_exec_allowlist_enforced) == "function" then
        return sys.is_exec_allowlist_enforced()
    end
    return luaAllowlistEnforced
end

function M.list_allowed_exec()
    if sys and type(sys.list_allowed_exec) == "function" then
        return sys.list_allowed_exec()
    end
    local out = {}
    for _, k in ipairs(util.keys(luaAllowedMirror)) do
        out[#out + 1] = luaAllowedMirror[k]
    end
    return out
end

function M.list_observed_exec()
    if sys and type(sys.list_observed_exec) == "function" then
        return sys.list_observed_exec()
    end
    return {}
end

-- Register EVERY executable's EXACT FULL PATH belonging to an installed manifest.
-- Pure single-file whitelist rule:
--   - System ports (`scope == "system"`) & plugins (`plugins/*`) are STRICTLY FORBIDDEN
--     from bulk-registering any directory (`fs.listdir` is NEVER run on host/system dirs
--     like `/usr/bin`!); they may ONLY register explicitly named individual executable
--     full paths (`bin_map`, `allowed_executables`, `ext_bin`, `resolved_origin`).
--   - Store-built non-plugin ports register ONLY individual executable files strictly
--     inside their own immutable `<store>/pkg/<output_key>/` prefix.
function M.register_manifest_executables(m)
    if type(m) ~= "table" then return 0 end
    local mKey = m.key
    local mSig = tostring(m.content_digest or m.tree_digest or m.prefix or "")
    if mKey and registeredManifestKeys[mKey] == mSig then
        return 0
    end
    local count = 0
    local src = (m.scope == "system") and "system" or "store"
    local owner = tostring(m.name or m.key or "unknown")
    local isPlugin = util.startswith(owner, "plugins/")
    local function add_file(p)
        if type(p) == "string" and p ~= "" and util.isabs(p) and not fs.isdir(p) then
            M.register_allowed_exec(p, src, owner)
            count = count + 1
        end
    end
    if type(m.bin_map) == "table" then
        for bName, p in pairs(m.bin_map) do
            add_file(p)
            -- Also register the isolated single-file thin wrapper `<m.prefix>/bin/<bName>`
            -- created by `plugins/channels/external` (strict single-file registration, ZERO dir scan!).
            if type(m.prefix) == "string" and m.prefix ~= "" and type(bName) == "string" and bName ~= "" then
                local wrap = util.join(m.prefix, "bin", bName)
                if fs.isfile(wrap) then add_file(wrap) end
                local exts = safety.get_executable_extensions(sys and sys.os and sys.os())
                if #exts > 0 then
                    local stem = safety.strip_executable_extension(bName)
                    for _, ext in ipairs(exts) do
                        local wrapExt = util.join(m.prefix, "bin", stem .. ext)
                        if fs.isfile(wrapExt) then add_file(wrapExt) end
                    end
                end
            end
        end
    end
    if type(m.allowed_executables) == "table" then
        for _, p in ipairs(m.allowed_executables) do add_file(p) end
    end
    if type(m.ext_bin) == "string" and m.ext_bin ~= "" then add_file(m.ext_bin) end
    if type(m.resolved_origin) == "string" and util.isabs(m.resolved_origin) and fs.is_executable(m.resolved_origin) then
        add_file(m.resolved_origin)
    end
    -- NEVER bulk-scan directories for `scope == "system"` or `plugins/*`!
    if src == "store" and not isPlugin and type(m.prefix) == "string" and m.prefix ~= "" then
        local dirs = {}
        if type(m.binaries) == "table" then
            for _, d in ipairs(m.binaries) do dirs[#dirs + 1] = d end
        end
        dirs[#dirs + 1] = util.join(m.prefix, "bin")
        local seenDir = {}
        for _, d in ipairs(dirs) do
            if type(d) == "string" and d ~= "" and not seenDir[d] and paths.is_inside(d, m.prefix) and fs.isdir(d) then
                seenDir[d] = true
                for _, entry in ipairs(fs.listdir(d) or {}) do
                    local full = util.join(d, entry)
                    if fs.is_executable(full) and not fs.isdir(full) then
                        add_file(full)
                    end
                end
            end
        end
    end
    if mKey then
        registeredManifestKeys[mKey] = mSig
    end
    return count
end

local _execRootCanonCache = {}

local function resolve_in_path(prog, pathEnv, opts)
    if not prog or prog == "" then return "" end
    if prog:find("/", 1, true) or prog:find("\\", 1, true) then
        -- When `clean_env == true` and `allowed_exec_roots` is enforced, reject absolute paths
        -- outside declared dependency prefixes / build / staging roots (prevents `/usr/bin/curl` bypass!).
        if opts and opts.clean_env == true and type(opts.allowed_exec_roots) == "table" and not opts.allow_host_exec then
            local absP = util.isabs(prog) and paths.norm(prog) or paths.norm(util.join(opts.cwd or fs.cwd(), prog))
            local okRoot = false
            for _, r in ipairs(opts.allowed_exec_roots) do
                if type(r) == "string" and r ~= "" then
                    local cr = _execRootCanonCache[r]
                    if not cr then
                        cr = paths.norm(r)
                        _execRootCanonCache[r] = cr
                    end
                    if paths.within_canon(absP, cr) then
                        okRoot = true; break
                    end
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
    local suffixes = { "" }
    for _, ext in ipairs(safety.get_executable_extensions(sys and sys.os and sys.os())) do
        suffixes[#suffixes + 1] = ext
    end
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
    trace.detail("exec:" .. util.basename(resolved ~= "" and resolved or cmd[1]))
    local code = sys.exec({
        cmd = cmd,
        cwd = opts.cwd,
        env = effEnv,
        log = opts.log,
        quiet = opts.quiet,
        clean_env = cleanEnv,
        limits = opts.limits,
    })
    trace.detail("")
    if code ~= 0 and opts.check ~= false then
        local extra = opts.log and ("\n  see log: " .. opts.log) or ""
        error("command failed (exit " .. tostring(code) .. "): " .. M.redact(table.concat(cmd, " ")) .. extra)
    end
    return code
end

function M.parallel_run(tasks, opts)
    opts = opts or {}
    if type(tasks) ~= "table" or #tasks == 0 then return {} end
    if #tasks == 1 or not (sys and type(sys.parallel_exec) == "function") or (tonumber(opts.jobs) or 0) == 1 then
        local out = {}
        for i, t in ipairs(tasks) do
            local topts = util.merge(opts, t.opts or {})
            topts.cwd = t.cwd or topts.cwd
            topts.env = t.env or topts.env
            topts.log = t.log or topts.log
            local code = M.run(t.cmd or t.argv or t, topts)
            out[i] = { code = code, ran = true }
        end
        return out
    end
    local normTasks = {}
    for i, t in ipairs(tasks) do
        local cmd = normalize(t.cmd or t.argv or t)
        if #cmd == 0 then error("parallel_run: empty command at task #" .. tostring(i)) end
        local topts = util.merge(opts, t.opts or {})
        local effEnv = util.deepcopy(t.env or topts.env or {})
        local cleanEnv = (topts.clean_env == true)
        local searchPath = effEnv.PATH or (not cleanEnv and sys.getenv("PATH") or "")
        local resolved = resolve_in_path(cmd[1], searchPath, topts)
        if cleanEnv and resolved == "" then
            error("E_HOST_TOOL_FORBIDDEN: executable '" .. tostring(cmd[1])
                  .. "' is not provided by any declared dependency in PATH")
        end
        safety.guard_exec(cmd, {
            resolved_prog = resolved ~= "" and resolved or cmd[1],
            clean_env = cleanEnv,
            allowed_exec_roots = topts.allowed_exec_roots,
            allow_host_mutate = topts.allow_host_mutate,
            cwd = t.cwd or topts.cwd,
        })
        normTasks[i] = {
            cmd = cmd,
            cwd = t.cwd or topts.cwd,
            env = effEnv,
            log = t.log or topts.log,
            quiet = (t.quiet ~= nil) and t.quiet or topts.quiet,
            clean_env = cleanEnv,
            capture = true,
            merge_stderr = true,
            limits = t.limits or topts.limits,
        }
    end
    trace.detail("parallel:" .. tostring(#normTasks) .. "x" .. util.basename(normTasks[1].cmd[1] or "cmd"))
    local results = sys.parallel_exec(normTasks, {
        jobs = tonumber(opts.jobs) or 0,
        fail_fast = (opts.fail_fast ~= false),
    })
    trace.detail("")
    for i, r in ipairs(results or {}) do
        if opts.log and r.ran and r.out and r.out ~= "" then
            fs.append(opts.log, M.redact(r.out))
        end
        if r.ran and r.code ~= 0 and opts.check ~= false then
            local extra = (r.out and r.out ~= "") and ("\n" .. M.redact(r.out)) or ""
            error("command failed (exit " .. tostring(r.code) .. "): "
                  .. M.redact(table.concat(normTasks[i].cmd, " ")) .. extra)
        end
    end
    return results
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
    trace.detail("capture:" .. util.basename(resolved ~= "" and resolved or cmd[1]))
    local code, out, err = sys.capture({
        cmd = cmd,
        cwd = opts.cwd,
        env = effEnv,
        clean_env = cleanEnv,
        merge_stderr = opts.merge_stderr == true,
        limits = opts.limits,
    })
    trace.detail("")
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
