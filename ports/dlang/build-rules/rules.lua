-- D Language DUB build adapter. Isolates DUB_HOME inside the build directory,
-- prefers LLVM-based ldc2 (with LLD) or falls back to dmd, and installs artifacts.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

function M.all(o)
    local exec = o.exec or gcpkg.exec
    local dub = o.dub or "dub"
    local src = o.src
    local prefix = o.prefix
    local buildDir = o.build_dir or util.join(src, ".dub-build")
    local dubHome = util.join(buildDir, ".dub-home")
    local bindir = util.join(prefix, "bin")
    local libdir = util.join(prefix, "lib")
    fs.mkdirs(dubHome)
    fs.mkdirs(bindir)
    fs.mkdirs(libdir)

    local env = util.merge(o.env or {}, {
        DUB_HOME = dubHome,
    })
    local isDebug = o.build_type and tostring(o.build_type):lower() == "debug"
    local compiler = o.compiler or "ldc2"
    local cmd = {
        dub, "build",
        "--build=" .. (isDebug and "debug" or "release"),
        "--compiler=" .. compiler,
    }
    local lld = env.GCPKG_LINKER
    if type(lld) == "string" and lld:lower():find("lld", 1, true) and fs.isfile(lld) then
        env.DFLAGS = ((env.DFLAGS or "") ~= "" and (env.DFLAGS .. " ") or "") .. "-L=-fuse-ld=" .. lld
    end
    for _, a in ipairs(o.args or {}) do
        cmd[#cmd + 1] = tostring(a)
    end
    exec(cmd, { cwd = src, log = o.log, env = env })

    exec({ "bash", "-c", [[find . -maxdepth 2 \( -name '*.a' -o -name '*.so*' \) -exec cp -a {} ]] .. libdir .. [[/ \; 2>/dev/null || true]] }, { cwd = src, log = o.log })
    exec({ "bash", "-c", [[find . -maxdepth 2 -type f -executable ! -name '*.sh' ! -name '*.so*' -exec cp -a {} ]] .. bindir .. [[/ \; 2>/dev/null || true]] }, { cwd = src, log = o.log })
    return {
        includes = { util.join(prefix, "include") },
        libdirs = { libdir },
        binaries = { bindir },
    }
end

function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.dub or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args, mopts.override_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    return M.all {
        src = srcDir, build_dir = ctx.build_dir,
        prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
        env = ctx.env, args = args, build_type = h.build_type,
        dub = cfg.dub, compiler = cfg.compiler,
    }
end

return M
