-- gcpkg.exec -- Pure microkernel process runner.
--
-- Contains ZERO compiler/toolchain/OS assumptions: path resolution delegates
-- to the active `platform` service on `gcpkg.bus`, and optional environment
-- augmentation delegates to plugins registered on the `exec_env` bus hook.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local bus = require("gcpkg.bus")
local M = {}

local function platform_svc()
    return bus.select_service("platform")
end

local function augment_env(env, opts)
    local out = util.deepcopy(env or {})
    if opts and opts.raw_env == true then return out end
    for _, extra in ipairs(bus.collect("exec_env", out, opts) or {}) do
        if type(extra) == "table" then
            for k, v in pairs(extra) do
                if out[k] == nil then out[k] = v end
            end
        end
    end
    return out
end

function M.redact(s)
    return (tostring(s):gsub("([%w][%w+%.%-]*://)[^/%s]+@", "%1***@"))
end

local function normalize(cmd)
    if type(cmd) == "string" then return { cmd } end
    local out = {}
    for i, v in ipairs(cmd or {}) do out[i] = tostring(v) end
    return out
end

local function resolve_tool_path(prog, env)
    if not prog or prog == "" then return "" end
    local pl = platform_svc()
    if pl and type(pl.has_path_sep) == "function" and pl.has_path_sep(prog) then
        return prog
    end
    if not pl and (prog:find("/", 1, true) or prog:find("\\", 1, true)) then
        return prog
    end
    local pathEnv = (type(env) == "table" and env.PATH) or gcpkg.sys.getenv("PATH") or ""
    local sepPat = (pl and pl.list_sep_pattern) or "[^:]+"
    local suffixes = (pl and pl.exe_suffixes) or {}
    for dir in pathEnv:gmatch(sepPat) do
        if dir ~= "" then
            local cand = util.join(dir, prog)
            if fs.isfile(cand) then return cand end
            for _, ext in ipairs(suffixes) do
                local c2 = cand .. ext
                if fs.isfile(c2) then return c2 end
            end
        end
    end
    return prog
end

function M.run(cmd, opts)
    opts = opts or {}
    cmd = normalize(cmd)
    if #cmd == 0 then error("exec: empty command") end
    local effEnv = augment_env(opts.env, opts)
    if opts.log then
        local toolPath = resolve_tool_path(cmd[1], effEnv)
        local cwdStr = opts.cwd and (" cwd=" .. tostring(opts.cwd)) or ""
        fs.append(opts.log, "[gcpkg:exec] tool=" .. toolPath .. cwdStr .. "\n")
        fs.append(opts.log, "+ " .. M.redact(table.concat(cmd, " ")) .. "\n")
    end
    local code = gcpkg.sys.exec({
        cmd = cmd,
        cwd = opts.cwd,
        env = effEnv,
        log = opts.log,
        quiet = opts.quiet,
    })
    if code ~= 0 and opts.check ~= false then
        local extra = opts.log and ("\n  see log: " .. opts.log) or ""
        error("command failed (exit " .. code .. "): " .. M.redact(table.concat(cmd, " ")) .. extra)
    end
    return code
end

function M.capture(cmd, opts)
    opts = opts or {}
    local code, out = gcpkg.sys.capture({
        cmd = normalize(cmd),
        cwd = opts.cwd,
        env = augment_env(opts.env, opts),
    })
    return out or "", code
end

function M.have(program, env)
    if type(program) ~= "string" or program == "" then return false end
    local pl = platform_svc()
    if pl and type(pl.has_path_sep) == "function" and pl.has_path_sep(program) then
        return fs.isfile(program)
    end
    if not pl and (program:find("/", 1, true) or program:find("\\", 1, true)) then
        return fs.isfile(program)
    end
    local pathEnv = (type(env) == "table" and env.PATH) or gcpkg.sys.getenv("PATH") or ""
    if pathEnv == "" and pl and pl.default_search_path then
        pathEnv = pl.default_search_path
    end
    local sepPat = (pl and pl.list_sep_pattern) or "[^:]+"
    local suffixes = (pl and pl.exe_suffixes) or {}
    for dir in pathEnv:gmatch(sepPat) do
        if dir ~= "" then
            local base = util.join(dir, program)
            if fs.isfile(base) then return true end
            for _, ext in ipairs(suffixes) do
                if fs.isfile(base .. ext) then return true end
            end
        end
    end
    return false
end

return M
