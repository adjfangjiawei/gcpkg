-- Zig build adapter. Runs `zig build` using the self-contained `zig` gcpkg
-- tool port on PATH, installing artifacts directly into <prefix> with all
-- Zig caches isolated inside the port's build directory.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

local function optimize_flag(build_type)
    local bt = tostring(build_type or "Release"):lower()
    if bt == "debug" then return "Debug" end
    if bt == "minsizerel" then return "ReleaseSmall" end
    if bt == "relwithdebinfo" then return "ReleaseSafe" end
    return "ReleaseFast"
end

function M.all(o)
    local exec = o.exec or gcpkg.exec
    local zig = o.zig or "zig"
    local src = o.src
    local prefix = o.prefix
    local buildDir = o.build_dir or util.join(src, ".zig-build")
    local cacheDir = util.join(buildDir, "zig-cache")
    local globalCache = util.join(buildDir, "zig-global-cache")
    fs.mkdirs(prefix)
    fs.mkdirs(cacheDir)
    fs.mkdirs(globalCache)

    local cmd = {
        zig, "build",
        "--prefix", prefix,
        "--cache-dir", cacheDir,
        "--global-cache-dir", globalCache,
    }
    local hasOpt = false
    for _, a in ipairs(o.args or {}) do
        local s = tostring(a)
        if s:match("^%-Doptimize=") or s:match("^%-Drelease") then
            hasOpt = true
        end
        cmd[#cmd + 1] = s
    end
    if not hasOpt and o.optimize ~= false then
        cmd[#cmd + 1] = "-Doptimize=" .. optimize_flag(o.build_type)
    end
    if o.step and tostring(o.step) ~= "" then
        cmd[#cmd + 1] = tostring(o.step)
    end

    exec(cmd, { cwd = src, log = o.log, env = o.env })
    return {
        includes = { util.join(prefix, "include") },
        libdirs = { util.join(prefix, "lib") },
        binaries = { util.join(prefix, "bin") },
    }
end

-- Recipe plugin entrypoint: invoked generically by the gcpkg microkernel (`recipe.lua`).
function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.zig or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args, mopts.override_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    return M.all {
        src = srcDir, build_dir = ctx.build_dir,
        prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
        env = ctx.env, args = args, build_type = h.build_type,
        zig = cfg.zig, step = cfg.step, optimize = cfg.optimize,
    }
end

return M
