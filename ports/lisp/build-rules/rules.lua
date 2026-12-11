-- Common Lisp ASDF build adapter supporting SBCL and ECL.
-- Isolates XDG_CACHE_HOME / FASL output inside ctx.build_dir and installs
-- source systems + compiled executables cleanly into <prefix>.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

function M.all(o)
    local exec = o.exec or gcpkg.exec
    local src = o.src
    local prefix = o.prefix
    local buildDir = o.build_dir or util.join(src, ".asdf-build")
    local cacheDir = util.join(buildDir, "cache")
    local sysDir = util.join(prefix, "share", "common-lisp", "source", o.system or "system")
    local bindir = util.join(prefix, "bin")
    fs.mkdirs(cacheDir)
    fs.mkdirs(sysDir)
    fs.mkdirs(bindir)

    local env = util.merge(o.env or {}, {
        XDG_CACHE_HOME = cacheDir,
        CL_SOURCE_REGISTRY = src .. "//",
    })

    local impl = o.impl or "sbcl"
    local systemName = o.system
    if systemName and systemName ~= "" then
        if impl == "ecl" then
            exec({
                "ecl", "--norc",
                "--eval", "(require :asdf)",
                "--eval", string.format('(asdf:load-system "%s")', systemName),
                "--eval", "(ext:quit 0)",
            }, { cwd = src, log = o.log, env = env })
        else
            exec({
                "sbcl", "--noinform", "--non-interactive", "--no-userinit",
                "--eval", "(require :asdf)",
                "--eval", string.format('(asdf:load-system "%s")', systemName),
            }, { cwd = src, log = o.log, env = env })
        end
    end
    exec({ "cp", "-a", src .. "/.", sysDir }, { log = o.log })
    return {
        includes = {},
        libdirs = { util.join(prefix, "lib") },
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
