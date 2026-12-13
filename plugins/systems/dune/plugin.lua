-- OCaml Dune Build-System Plugin (`plugins/systems/dune`) (Boundary #61).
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

        local function resolve_dune(o)
            if o and type(o.dune) == "string" and o.dune ~= "" then return o.dune end
            local bin = find_dep_bin(fs, scope:dep("ports/ocaml"), isWin and { "dune.exe", "dune" } or { "dune" })
            if bin then return bin end
            error("E_HOST_TOOL_FORBIDDEN: dune binary not found in installed ports/ocaml")
        end

        local function all(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local duneBin = resolve_dune(o)
            local src = assert(o.src, "dune.all: missing src")
            local prefix = assert(o.prefix, "dune.all: missing prefix")
            local buildDir = o.build_dir or util.join(src, "_build")
            local isDebug = o.build_type and tostring(o.build_type):lower() == "debug"
            fs.mkdirs(buildDir)
            fs.mkdirs(prefix)

            local buildCmd = { duneBin, "build", "--build-dir=" .. buildDir, "--profile=" .. (isDebug and "dev" or "release") }
            if o.jobs and tonumber(o.jobs) then
                buildCmd[#buildCmd + 1] = "-j"
                buildCmd[#buildCmd + 1] = tostring(math.max(1, math.floor(tonumber(o.jobs))))
            end
            for _, a in ipairs(o.args or {}) do buildCmd[#buildCmd + 1] = tostring(a) end
            exec(buildCmd, { cwd = src, log = o.log, env = o.env })
            exec({ duneBin, "install", "--build-dir=" .. buildDir, "--prefix=" .. prefix, "--libdir=" .. util.join(prefix, "lib") },
                 { cwd = src, log = o.log, env = o.env })
            return { includes = { util.join(prefix, "include") }, libdirs = { util.join(prefix, "lib") }, binaries = { util.join(prefix, "bin") } }
        end

        local api = {
            name = "dune",
            priority = 100,
            markers = { "dune-project" },
            all = all,
            run_recipe = function(spec, ctx, h)
                local opt = ctx.options or {}
                local cfg = spec.dune or {}
                local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir) or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
                return all({
                    src = srcDir, build_dir = ctx.build_dir, prefix = ctx.prefix,
                    exec = ctx.exec, log = ctx.log, jobs = opt.jobs or cfg.jobs or ctx.jobs,
                    env = ctx.env, build_type = h.build_type, dune = cfg.dune,
                    args = h.apply_args(util.concat(util.deepcopy(cfg.args or {}), h.feature_args or {}), opt),
                })
            end,
        }
        return { api = api, services = { build_systems = { dune = { name = "dune", impl = api, priority = 100 } } } }
    end,
}
