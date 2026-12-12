-- Fortran Package Manager (fpm) build adapter. Supports LLVM flang and gfortran
-- with isolated build directory and clean installation into <prefix>.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

function M.all(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local fpm = o.fpm or "fpm"
    local src = assert(o.src, "fpm.all: missing src")
    local prefix = assert(o.prefix, "fpm.all: missing prefix")
    local buildDir = o.build_dir or util.join(src, "build")
    local isDebug = o.build_type and tostring(o.build_type):lower() == "debug"
    fs.mkdirs(buildDir)
    fs.mkdirs(prefix)

    local env = util.merge(o.env or {}, { FPM_BUILD_DIR = buildDir })
    local cmd = {
        fpm, "install",
        "--prefix", prefix,
        "--profile", isDebug and "debug" or "release",
    }
    if o.jobs and tonumber(o.jobs) then
        env.FPM_NUM_JOBS = tostring(math.tointeger(math.floor(tonumber(o.jobs))) or 1)
    end
    if o.compiler and o.compiler ~= "" then
        cmd[#cmd + 1] = "--compiler"
        cmd[#cmd + 1] = tostring(o.compiler)
    end
    for _, a in ipairs(o.args or {}) do
        cmd[#cmd + 1] = tostring(a)
    end
    exec(cmd, { cwd = src, log = o.log, env = env })
    return {
        includes = { util.join(prefix, "include") },
        libdirs = { util.join(prefix, "lib") },
        binaries = { util.join(prefix, "bin") },
    }
end

function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.fpm or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args, mopts.override_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    return M.all {
        src = srcDir, build_dir = ctx.build_dir,
        prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
        jobs = opt.jobs or cfg.jobs or ctx.jobs,
        env = ctx.env, args = args, build_type = h.build_type,
        fpm = cfg.fpm, compiler = cfg.compiler,
    }
end

return M
