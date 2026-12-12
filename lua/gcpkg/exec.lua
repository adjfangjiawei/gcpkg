local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local toolchain = require("gcpkg.toolchain")
local platform = require("gcpkg.platform")
local M = {}

-- Every child process inherits the selected cross flags. If the caller already
-- injected them (port/project/meta build env), do not append or overwrite flags
-- (which would clobber driver-specific port environments).
local function withToolchain(env, opts)
    if opts and opts.toolchain == false then
        return env or {}
    end
    -- If caller already populated GCPKG_LINKER / GCPKG_COMPILER_FLAGS / GCPKG_CC_REAL
    -- (from port/project/meta build env), respect its exact compiler-family env.
    if type(env) == "table" and (
        (type(env.GCPKG_LINKER) == "string" and env.GCPKG_LINKER ~= "") or
        (type(env.GCPKG_COMPILER_FLAGS) == "string" and env.GCPKG_COMPILER_FLAGS ~= "") or
        (type(env.GCPKG_CC_REAL) == "string" and env.GCPKG_CC_REAL ~= "")
    ) then
        return env
    end
    local ok, extra = pcall(toolchain.env, env)
    if not ok or type(extra) ~= "table" then
        return env or {}
    end
    return util.merge(env or {}, extra)
end

-- Never write proxy/URL credentials into a build log or error message.
function M.redact(s)
    return (tostring(s):gsub("([%w][%w+%.%-]*://)[^/%s]+@", "%1***@"))
end

local function normalize(cmd)
    if type(cmd) == "string" then
        return { cmd }
    end
    local out = {}
    for i, v in ipairs(cmd or {}) do
        out[i] = tostring(v)
    end
    return out
end

local function resolveToolPath(prog, env)
    if not prog or prog == "" then return "" end
    if platform.call("has_path_sep", prog) then
        return prog
    end
    local pathEnv = (type(env) == "table" and env.PATH) or gcpkg.sys.getenv("PATH") or ""
    local sepPat = platform.field("list_sep_pattern", "[^:]+")
    local suffixes = platform.field("exe_suffixes", {})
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

-- exec(cmd, opts) -> exit code; raises on failure unless opts.check = false.
-- opts: cwd, env, log, quiet, check
function M.run(cmd, opts)
    opts = opts or {}
    cmd = normalize(cmd)
    if #cmd == 0 then
        error("exec: empty command")
    end
    local effEnv = withToolchain(opts.env, opts)
    if opts.log then
        local toolPath = resolveToolPath(cmd[1], effEnv)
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

-- capture(cmd, opts) -> stdout string, exit code
function M.capture(cmd, opts)
    opts = opts or {}
    local code, out = gcpkg.sys.capture({
        cmd = normalize(cmd),
        cwd = opts.cwd,
        env = withToolchain(opts.env, opts),
    })
    return out or "", code
end

function M.have(program, env)
    if type(program) ~= "string" or program == "" then
        return false
    end
    if platform.call("has_path_sep", program) then
        return fs.isfile(program)
    end
    local pathEnv = (type(env) == "table" and env.PATH) or gcpkg.sys.getenv("PATH") or ""
    if pathEnv == "" then
        pathEnv = platform.field("default_search_path", "")
    end
    local sepPat = platform.field("list_sep_pattern", "[^:]+")
    local suffixes = platform.field("exe_suffixes", {})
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
