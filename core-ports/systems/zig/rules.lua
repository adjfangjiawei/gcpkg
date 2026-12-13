-- Zig build adapter. Runs `zig build` using `toolchains/zig--ziglang` on PATH,
-- installing artifacts directly into <prefix> with all Zig caches isolated
-- inside the port's build directory.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local toolchain = require("gcpkg.toolchain")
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

local function optimize_flag(build_type)
    local bt = tostring(build_type or "Release"):lower()
    local om = bs_meta().optimize_map or {}
    return om[bt] or om.release or "ReleaseFast"
end

function M.all(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local zig = o.zig or "zig"
    local src = assert(o.src, "zig.all: missing src")
    local prefix = assert(o.prefix, "zig.all: missing prefix")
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
    if o.jobs and tonumber(o.jobs) then
        cmd[#cmd + 1] = "-j" .. tostring(math.tointeger(math.floor(tonumber(o.jobs))) or 1)
    end
    local hasOpt, hasTarget = false, false
    for _, a in ipairs(o.args or {}) do
        local s = tostring(a)
        if s:match("^%-Doptimize=") or s:match("^%-Drelease") then
            hasOpt = true
        end
        if s:match("^%-Dtarget=") then
            hasTarget = true
        end
        cmd[#cmd + 1] = s
    end
    if not hasTarget and toolchain.is_cross and toolchain.is_cross() then
        local zt = toolchain.zig_target and toolchain.zig_target() or nil
        if zt and zt ~= "" then
            cmd[#cmd + 1] = "-Dtarget=" .. zt
        end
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
        jobs = opt.jobs or cfg.jobs or ctx.jobs,
        env = ctx.env, args = args, build_type = h.build_type,
        zig = cfg.zig, step = cfg.step, optimize = cfg.optimize,
    }
end

return M
