-- D Language DUB Build-System Plugin (`plugins/systems/dub`) (Boundary #61: Hermetic --skip-registry=all Default).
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

        local function resolve_dub(o)
            if o and type(o.dub) == "string" and o.dub ~= "" then return o.dub end
            local bin = find_dep_bin(fs, scope:dep("ports/dlang"), isWin and { "dub.exe", "dub" } or { "dub" })
            if bin then return bin end
            error("E_HOST_TOOL_FORBIDDEN: dub binary not found in installed ports/dlang")
        end

        local function all(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local src = assert(o.src, "dub.all: missing src")
            local prefix = assert(o.prefix, "dub.all: missing prefix")
            local buildDir = o.build_dir or util.join(src, ".dub-build")
            local dubHome = util.join(buildDir, ".dub-home")
            local bindir = util.join(prefix, "bin")
            local libdir = util.join(prefix, "lib")
            fs.mkdirs(dubHome)
            fs.mkdirs(bindir)
            fs.mkdirs(libdir)

            local isDebug = o.build_type and tostring(o.build_type):lower() == "debug"
            local env = util.merge(o.env or {}, { DUB_HOME = dubHome })
            local cmd = { resolve_dub(o), "build", "--build=" .. (isDebug and "debug" or "release") }
            if o.allow_network_build ~= true then cmd[#cmd + 1] = "--skip-registry=all" end
            if o.compiler and o.compiler ~= "" then cmd[#cmd + 1] = "--compiler=" .. tostring(o.compiler) end
            for _, a in ipairs(o.args or {}) do cmd[#cmd + 1] = tostring(a) end
            exec(cmd, { cwd = src, log = o.log, env = env })
            for _, name in ipairs(fs.listdir(src) or {}) do
                local p = util.join(src, name)
                if fs.isfile(p) and (name:match("%.a$") or name:match("%.so") or name:match("%.lib$")) then
                    fs.copy(p, util.join(libdir, name))
                end
            end
            return { includes = {}, libdirs = { libdir }, binaries = { bindir } }
        end

        local api = {
            name = "dub",
            priority = 110,
            markers = { "dub.json", "dub.sdl" },
            all = all,
            run_recipe = function(spec, ctx, h)
                local opt = ctx.options or {}
                local cfg = spec.dub or {}
                local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir) or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
                return all({
                    src = srcDir, build_dir = ctx.build_dir, prefix = ctx.prefix,
                    exec = ctx.exec, log = ctx.log, env = ctx.env, build_type = h.build_type,
                    args = h.apply_args(util.concat(util.deepcopy(cfg.args or {}), h.feature_args or {}), opt),
                    dub = cfg.dub, compiler = cfg.compiler,
                    allow_network_build = opt.allow_network_build or ctx.allow_network_build,
                })
            end,
        }
        return { api = api, services = { build_systems = { dub = { name = "dub", impl = api, priority = 110 } } } }
    end,
}
