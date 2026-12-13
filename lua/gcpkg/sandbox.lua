-- gcpkg.sandbox -- Sealed Lua `_ENV` & capability-gated permission enforcement
-- (Boundaries #69 & #74).
--
-- Microkernel invariant:
--   `gcpkg.sys` is NEVER exposed inside the `_ENV` of any port's `build.lua`,
--   `plugin.lua`, `use.lua`, or `run.lua`. Every port/plugin script executes
--   inside a fresh sealed `_ENV` and interacts with the outside world strictly
--   through its dependency-scoped, permission-checked `ctx` / `scope` handle.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local paths = require("gcpkg.paths")
local sys = gcpkg.sys

local M = {}

-- Registered secret values to redact from logs and process output.
local _secretValues = {}

function M.register_secret_redaction(val)
    if type(val) == "string" and #val >= 4 then
        _secretValues[val] = true
    end
end

function M.redact_secrets(text)
    local s = tostring(text or "")
    s = s:gsub("([%w][%w+%.%-]*://)[^/%s]+@", "%1***@")
    for sec in pairs(_secretValues) do
        local esc = sec:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
        s = s:gsub(esc, "***")
    end
    return s
end

-- Pure stateless microkernel helpers safe to `require` inside any sealed port/plugin.
-- NOTE: `gcpkg.yaml` is wrapped to expose ONLY in-memory `parse(text)` (NEVER `parse_file`
-- which would bypass `make_fs_proxy` read_roots — Boundary #69!).
local _rawYaml = require("gcpkg.yaml")
local SAFE_YAML = {
    parse = function(text) return _rawYaml.parse(text) end,
}

local SAFE_MODULES = {
    ["gcpkg.util"] = true,
    ["gcpkg.json"] = true,
    ["gcpkg.version"] = true,
    ["gcpkg.log"] = true,
    ["gcpkg.abi"] = true,
}

local function check_path_list(targetPath, allowedRoots)
    local normP = paths.norm(targetPath)
    for _, r in ipairs(allowedRoots or {}) do
        if type(r) == "string" and r ~= "" and paths.is_inside(normP, r) then
            return true
        end
    end
    return false
end

-- Build a permission-checked `fs` proxy for a port/plugin execution context.
function M.make_fs_proxy(opts)
    opts = opts or {}
    local readRoots = opts.read_roots or {}
    local writeRoots = opts.write_roots or {}
    local unrestrictedRead = (opts.unrestricted_read == true)
    local allowExtSymlink = (opts.allow_external_symlink == true)

    local function assertRead(p)
        if unrestrictedRead then return end
        if check_path_list(p, readRoots) or check_path_list(p, writeRoots) then
            return
        end
        error("E_SANDBOX_VIOLATION: read outside permitted roots: " .. tostring(p))
    end

    local function assertWrite(p)
        paths.assert_write(p)
        if #writeRoots > 0 and not check_path_list(p, writeRoots) then
            error("E_SANDBOX_VIOLATION: write outside permitted port roots: " .. tostring(p))
        end
    end

    local function assertUnlink(p)
        paths.assert_unlink_safe(p)
        if #writeRoots > 0 then
            local np = paths.norm_parent(p)
            local ok = false
            for _, r in ipairs(writeRoots) do
                if type(r) == "string" and r ~= "" and paths.is_inside(np, r) then
                    ok = true; break
                end
            end
            if not ok then
                error("E_SANDBOX_VIOLATION: unlink outside permitted port roots: " .. tostring(p))
            end
        end
    end

    return {
        read = function(p) assertRead(p); return fs.read(p) end,
        read_head = function(p, n) assertRead(p); return fs.read_head(p, n) end,
        lines = function(p) assertRead(p); return fs.lines(p) end,
        isfile = function(p) return fs.isfile(p) end,
        isdir = function(p) return fs.isdir(p) end,
        exists = function(p) return fs.exists(p) end,
        is_symlink = function(p) return fs.is_symlink(p) end,
        listdir = function(p) assertRead(p); return fs.listdir(p) end,
        walk_files = function(p) assertRead(p); return fs.walk_files(p) end,
        mtime = function(p) return fs.mtime(p) end,
        size = function(p) return fs.size(p) end,
        realpath = function(p) return fs.realpath(p) end,
        sha256_file = function(p) assertRead(p); return fs.sha256_file(p) end,
        cwd = function() return fs.cwd() end,
        mkdirs = function(p) assertWrite(p); return fs.mkdirs(p) end,
        write = function(p, data) assertWrite(p); return fs.write(p, data) end,
        append = function(p, data) assertWrite(p); return fs.append(p, data) end,
        copy = function(src, dst) assertRead(src); assertWrite(dst); return fs.copy(src, dst) end,
        copy_tree = function(src, dst) assertRead(src); assertWrite(dst); return fs.copy_tree(src, dst) end,
        rename = function(src, dst) assertWrite(src); assertWrite(dst); return fs.rename(src, dst) end,
        chmod = function(p, mode) assertWrite(p); return fs.chmod(p, mode) end,
        rm = function(p) assertUnlink(p); return fs.rm(p) end,
        symlink = function(target, link, sopts)
            assertUnlink(link)
            local merged = util.merge(sopts or {}, {
                allow_external_target = allowExtSymlink or (sopts and sopts.allow_external_target),
            })
            return fs.symlink(target, link, merged)
        end,
    }
end

-- Create a non-serializable secret accessor gated by `permissions.secrets`.
function M.make_secret_fn(permissions)
    local allowed = {}
    if type(permissions) == "table" and type(permissions.secrets) == "table" then
        for _, name in ipairs(permissions.secrets) do
            allowed[tostring(name)] = true
        end
    end
    return function(name)
        name = tostring(name or "")
        if not allowed[name] then
            error("E_SANDBOX_VIOLATION: undeclared secret '" .. name .. "' (declare under permissions.secrets)")
        end
        local val = sys.getenv("GCPKG_SECRET_" .. name) or sys.getenv(name)
        if val and val ~= "" then
            M.register_secret_redaction(val)
        end
        return val
    end
end

-- Construct a fresh sealed `_ENV` table with ZERO direct access to `gcpkg.sys`.
function M.create_env(opts)
    opts = opts or {}
    local perms = type(opts.permissions) == "table" and opts.permissions or {}
    local scope = opts.scope
    local env = {
        assert = assert,
        error = error,
        ipairs = ipairs,
        pairs = pairs,
        next = next,
        select = select,
        tonumber = tonumber,
        tostring = tostring,
        type = type,
        pcall = pcall,
        xpcall = xpcall,
        setmetatable = setmetatable,
        getmetatable = getmetatable,
        rawget = rawget,
        rawset = rawset,
        rawequal = rawequal,
        rawlen = rawlen,
        table = table,
        string = string,
        math = math,
        utf8 = utf8,
        print = print,
        warn = warn,
        os = {
            time = os.time,
            date = os.date,
            clock = os.clock,
            difftime = os.difftime,
            getenv = function(k)
                local allowEnv = perms.env_read
                if allowEnv == true or (type(allowEnv) == "table" and util.contains(allowEnv, k)) then
                    return sys.getenv(k)
                end
                error("E_SANDBOX_VIOLATION: os.getenv('" .. tostring(k) .. "') denied (declare permissions.env_read)")
            end,
        },
    }

    if opts.port_dir then env.GCPKG_PORT_DIR = opts.port_dir end
    if opts.port_meta then env.GCPKG_PORT_META = util.deepcopy(opts.port_meta) end

    -- Scoped `require`: only pure stateless microkernel modules OR APIs explicitly
    -- exported by plugins inside `scope`. NEVER exposes `gcpkg.sys` or undeclared plugins!
    env.require = function(modName)
        modName = tostring(modName or "")
        if modName == "gcpkg.yaml" then
            return SAFE_YAML
        end
        if SAFE_MODULES[modName] then
            return require(modName)
        end
        if scope and type(scope.resolve_module) == "function" then
            local mod = scope:resolve_module(modName)
            if mod ~= nil then return mod end
        end
        error("E_UNDECLARED_PLUGIN_DEPENDENCY: module '" .. modName
              .. "' is not available in this port's declared dependency scope")
    end

    -- Safe sibling loader for `<family>/_common.lua` or local helper scripts inside
    -- the port's own directory / family root directory (loaded under the SAME sealed `_ENV`).
    local siblingRoots = {}
    if opts.port_dir then
        siblingRoots[#siblingRoots + 1] = paths.norm(opts.port_dir)
        siblingRoots[#siblingRoots + 1] = paths.norm(util.dirname(opts.port_dir))
    end
    if opts.family_dir then
        siblingRoots[#siblingRoots + 1] = paths.norm(opts.family_dir)
    end
    if opts.extra_code_roots then
        for _, r in ipairs(opts.extra_code_roots) do
            siblingRoots[#siblingRoots + 1] = paths.norm(r)
        end
    end
    env.load_local = function(filePath)
        local target = util.isabs(filePath) and filePath or util.join(opts.port_dir or ".", filePath)
        if not check_path_list(target, siblingRoots) then
            error("E_SANDBOX_VIOLATION: load_local refused path outside port/family directory: " .. tostring(target))
        end
        return sys.loadchunk_env(target, env)
    end

    -- Minimal safe `gcpkg` facade (NO `gcpkg.sys`!).
    env.gcpkg = {
        version = gcpkg.version,
        util = util,
        json = require("gcpkg.json"),
        yaml = SAFE_YAML,
        version_util = require("gcpkg.version"),
        log = require("gcpkg.log"),
        load_local = env.load_local,
    }
    env._G = env
    return env
end

-- Load and execute a Lua file inside a fresh or caller-provided sealed `_ENV`.
function M.load_file(path, opts)
    local env = (opts and opts._env) or M.create_env(opts)
    local ok, res = pcall(sys.loadchunk_env, path, env)
    if not ok then error(res, 0) end
    return res, env
end

return M
