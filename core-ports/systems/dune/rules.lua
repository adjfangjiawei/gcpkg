-- OCaml Dune build adapter. Builds OCaml libraries/executables with isolated
-- --build-dir and installs directly into <prefix>.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

function M.all(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local dune = o.dune or "dune"
    local src = assert(o.src, "dune.all: missing src")
    local prefix = assert(o.prefix, "dune.all: missing prefix")
    local buildDir = o.build_dir or util.join(src, "_build")
    local isDebug = o.build_type and tostring(o.build_type):lower() == "debug"
    fs.mkdirs(buildDir)
    fs.mkdirs(prefix)

    local buildCmd = {
        dune, "build",
        "--build-dir=" .. buildDir,
        "--profile=" .. (isDebug and "dev" or "release"),
    }
    if o.jobs and tonumber(o.jobs) then
        buildCmd[#buildCmd + 1] = "-j"
        buildCmd[#buildCmd + 1] = tostring(math.tointeger(math.floor(tonumber(o.jobs))) or 1)
    end
    for _, a in ipairs(o.args or {}) do
        buildCmd[#buildCmd + 1] = tostring(a)
    end
    exec(buildCmd, { cwd = src, log = o.log, env = o.env })

    local instCmd = {
        dune, "install",
        "--build-dir=" .. buildDir,
        "--prefix=" .. prefix,
        "--libdir=" .. util.join(prefix, "lib"),
    }
    exec(instCmd, { cwd = src, log = o.log, env = o.env })
    return {
        includes = { util.join(prefix, "include") },
        libdirs = { util.join(prefix, "lib") },
        binaries = { util.join(prefix, "bin") },
    }
end

function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.dune or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args, mopts.override_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    return M.all {
        src = srcDir, build_dir = ctx.build_dir,
        prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
        jobs = opt.jobs or cfg.jobs or ctx.jobs,
        env = ctx.env, args = args, build_type = h.build_type, dune = cfg.dune,
    }
end

return M
