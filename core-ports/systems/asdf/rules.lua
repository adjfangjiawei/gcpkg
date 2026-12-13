-- Common Lisp ASDF build adapter supporting SBCL and ECL.
-- Isolates XDG_CACHE_HOME / FASL output inside ctx.build_dir and installs
-- source systems + compiled executables cleanly into <prefix>.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")
local _ruleDir = _G.GCPKG_RULE_DIR
local _bsMeta = nil
local function bs_meta()
    if _bsMeta then return _bsMeta end
    if _ruleDir then
        local p = util.join(_ruleDir, "features.yaml")
        if fs.isfile(p) then
            local ok, parsed = pcall(yaml.parse, fs.read(p) or "")
            if ok and type(parsed) == "table" and type(parsed.build_system) == "table" then
                _bsMeta = parsed.build_system
                return _bsMeta
            end
        end
    end
    _bsMeta = {}
    return _bsMeta
end
local M = {}

local function lisp_escape(s)
    return tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"')
end

local function copy_tree(src, dst)
    fs.mkdirs(dst)
    for _, name in ipairs(fs.listdir(src) or {}) do
        if name ~= ".git" and name ~= ".asdf-build" then
            local s = util.join(src, name)
            local d = util.join(dst, name)
            if fs.isdir(s) then
                copy_tree(s, d)
            elseif fs.isfile(s) then
                fs.copy(s, d)
            end
        end
    end
end

function M.all(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local src = assert(o.src, "asdf.all: missing src")
    local prefix = assert(o.prefix, "asdf.all: missing prefix")
    local buildDir = o.build_dir or util.join(src, ".asdf-build")
    local cacheDir = util.join(buildDir, "cache")
    local sysDir = util.join(prefix, "share", "common-lisp", "source", o.system or "system")
    local bindir = util.join(prefix, "bin")
    fs.mkdirs(cacheDir)
    fs.mkdirs(sysDir)
    fs.mkdirs(bindir)

    local prevReg = (o.env and o.env.CL_SOURCE_REGISTRY) or gcpkg.sys.getenv("CL_SOURCE_REGISTRY") or ""
    local sep = (gcpkg.sys.os() == "windows") and ";" or ":"
    local env = util.merge(o.env or {}, {
        XDG_CACHE_HOME = cacheDir,
        CL_SOURCE_REGISTRY = src .. "//" .. (prevReg ~= "" and (sep .. prevReg) or ""),
    })

    local bm = bs_meta()
    local implName = o.impl or bm.default_impl or "sbcl"
    local implSpec = (bm.implementations or {})[implName] or { bin = implName, base_args = {} }
    local systemName = o.system
    if systemName and systemName ~= "" then
        local safeSys = lisp_escape(systemName)
        local cmd = { implSpec.bin or implName }
        for _, a in ipairs(implSpec.base_args or {}) do cmd[#cmd + 1] = a end
        cmd[#cmd + 1] = "--eval"; cmd[#cmd + 1] = "(require :asdf)"
        cmd[#cmd + 1] = "--eval"; cmd[#cmd + 1] = string.format('(asdf:load-system "%s")', safeSys)
        if implSpec.quit_eval and implSpec.quit_eval ~= "" then
            cmd[#cmd + 1] = "--eval"; cmd[#cmd + 1] = implSpec.quit_eval
        end
        exec(cmd, { cwd = src, log = o.log, env = env })
    end
    copy_tree(src, sysDir)
    local libdir = util.join(prefix, "lib")
    return {
        includes = {},
        libdirs = fs.isdir(libdir) and { libdir } or {},
        binaries = { bindir },
    }
end

function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local cfg = spec.asdf or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    return M.all {
        src = srcDir, build_dir = ctx.build_dir,
        prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
        env = ctx.env, impl = cfg.impl, system = cfg.system or spec.name,
    }
end

return M
