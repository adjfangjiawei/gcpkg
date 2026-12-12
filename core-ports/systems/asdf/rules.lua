-- Common Lisp ASDF build adapter supporting SBCL and ECL.
-- Isolates XDG_CACHE_HOME / FASL output inside ctx.build_dir and installs
-- source systems + compiled executables cleanly into <prefix>.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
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

    local impl = o.impl or "sbcl"
    local systemName = o.system
    if systemName and systemName ~= "" then
        local safeSys = lisp_escape(systemName)
        if impl == "ecl" then
            exec({
                "ecl", "--norc",
                "--eval", "(require :asdf)",
                "--eval", string.format('(asdf:load-system "%s")', safeSys),
                "--eval", "(ext:quit 0)",
            }, { cwd = src, log = o.log, env = env })
        else
            exec({
                "sbcl", "--noinform", "--non-interactive", "--no-userinit",
                "--eval", "(require :asdf)",
                "--eval", string.format('(asdf:load-system "%s")', safeSys),
            }, { cwd = src, log = o.log, env = env })
        end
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
