-- Fortran Package Manager (fpm) Build-System Plugin (`plugins/systems/fpm`) (Boundary #61).
local util = require("gcpkg.util")

local function find_dep_bin(fs, dep, names)
    if not dep then return nil end
    if type(dep.bin_map) == "table" then
        for _, n in ipairs(names) do
            if dep.bin_map[n] and fs.isfile(dep.bin_map[n]) then return dep.bin_map[n] end
        end
    end
    if dep.prefix then
        for _, n in ipairs(names) do
            local cand = util.join(dep.prefix, "bin", n)
            if fs.isfile(cand) then return cand end
        end
    end
    return nil
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local isWin = (util.path_sep() == ";")

        local function resolve_fpm(o)
            if o and type(o.fpm) == "string" and o.fpm ~= "" then return o.fpm end
            local bin = find_dep_bin(fs, scope:dep("ports/fortran"), isWin and { "fpm.exe", "fpm" } or { "fpm" })
            if bin then return bin end
            error("E_HOST_TOOL_FORBIDDEN: fpm binary not found in installed ports/fortran")
        end

        local function all(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local src = assert(o.src, "fpm.all: missing src")
            local prefix = assert(o.prefix, "fpm.all: missing prefix")
            local buildDir = o.build_dir or util.join(src, "build")
            local isDebug = o.build_type and tostring(o.build_type):lower() == "debug"
            fs.mkdirs(buildDir)
            fs.mkdirs(prefix)

            local env = util.merge(o.env or {}, { FPM_BUILD_DIR = buildDir })
            if o.jobs and tonumber(o.jobs) then
                env.FPM_NUM_JOBS = tostring(math.max(1, math.floor(tonumber(o.jobs))))
            end
            local cmd = { resolve_fpm(o), "install", "--prefix", prefix, "--profile", isDebug and "debug" or "release" }
            if o.compiler and o.compiler ~= "" then cmd[#cmd + 1] = "--compiler"; cmd[#cmd + 1] = tostring(o.compiler) end
            for _, a in ipairs(o.args or {}) do cmd[#cmd + 1] = tostring(a) end
            exec(cmd, { cwd = src, log = o.log, env = env })
            return { includes = { util.join(prefix, "include") }, libdirs = { util.join(prefix, "lib") }, binaries = { util.join(prefix, "bin") } }
        end

        local api = {
            name = "fpm",
            priority = 115,
            markers = { "fpm.toml" },
            all = all,
            run_recipe = function(spec, ctx, h)
                local opt = ctx.options or {}
                local cfg = spec.fpm or {}
                local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir) or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
                return all({
                    src = srcDir, build_dir = ctx.build_dir, prefix = ctx.prefix,
                    exec = ctx.exec, log = ctx.log, jobs = opt.jobs or cfg.jobs or ctx.jobs,
                    env = ctx.env, build_type = h.build_type, fpm = cfg.fpm, compiler = cfg.compiler,
                    args = h.apply_args(util.concat(util.deepcopy(cfg.args or {}), h.feature_args or {}), opt),
                })
            end,
        }
        return { api = api, services = { build_systems = { fpm = { name = "fpm", impl = api, priority = 115 } } } }
    end,
}
