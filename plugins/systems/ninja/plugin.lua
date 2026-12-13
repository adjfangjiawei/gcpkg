-- Ninja Direct Build-System Plugin (Boundary #7).
-- Resolves `ninja` strictly from `ports/ninja--ninja-build` in scope and exports `-t compdb`.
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

        local function resolve_ninja(o)
            if o and type(o.ninja) == "string" and o.ninja ~= "" then return o.ninja end
            local dep = scope:dep("ports/ninja--ninja-build")
            local bin = find_dep_bin(fs, dep, isWin and { "ninja.exe", "ninja" } or { "ninja" })
            if bin then return bin end
            if o and type(o.ctx_dep) == "function" then
                local cdep = o.ctx_dep("ports/ninja--ninja-build")
                local cbin = find_dep_bin(fs, cdep, isWin and { "ninja.exe", "ninja" } or { "ninja" })
                if cbin then return cbin end
            end
            error("E_HOST_TOOL_FORBIDDEN: ninja binary not found in installed ports/ninja--ninja-build")
        end

        local function all(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local capture = o.capture or function(cmd, opts) return scope:capture(cmd, opts) end
            local cwd = assert(o.cwd or o.build_dir or o.src, "ninja.all: missing cwd/build_dir/src")
            local ninjaBin = resolve_ninja(o)
            local cmd = { ninjaBin, "-C", cwd }
            if o.jobs then
                cmd[#cmd + 1] = "-j"
                cmd[#cmd + 1] = tostring(o.jobs)
            end
            for _, a in ipairs(o.args or {}) do cmd[#cmd + 1] = tostring(a) end
            for _, t in ipairs(o.targets or {}) do cmd[#cmd + 1] = tostring(t) end
            exec(cmd, { cwd = cwd, log = o.log, env = o.env })

            local compdbFiles = {}
            local compdbPath = util.join(cwd, "compile_commands.json")
            if o.export_compdb ~= false and not fs.isfile(compdbPath) then
                local out, code = capture({ ninjaBin, "-C", cwd, "-t", "compdb" }, { env = o.env })
                if code == 0 and type(out) == "string" and out ~= "" then
                    fs.write(compdbPath, out)
                    compdbFiles[#compdbFiles + 1] = compdbPath
                end
            elseif fs.isfile(compdbPath) then
                compdbFiles[#compdbFiles + 1] = compdbPath
            end
            return { compdb_files = compdbFiles }
        end

        local function run_recipe(spec, ctx, h)
            local opt = ctx.options or {}
            local cfg = spec.ninja or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
            local args = h.apply_args(util.concat(util.deepcopy(cfg.args or {}), h.feature_args or {}), opt)
            return all({
                cwd = srcDir,
                exec = ctx.exec,
                capture = ctx.capture,
                ctx_dep = ctx.dep,
                log = ctx.log,
                jobs = opt.jobs or cfg.jobs or ctx.jobs,
                env = ctx.env,
                args = args,
                targets = opt.targets or cfg.targets,
                ninja = cfg.ninja,
            })
        end

        local function run_inner(ctx, opts, compdb, h)
            local res = all({
                cwd = ctx.project_dir,
                exec = ctx.exec,
                capture = ctx.capture,
                ctx_dep = ctx.dep,
                log = ctx.log,
                jobs = ctx.jobs,
                env = ctx.env,
            })
            for _, p in ipairs(res.compdb_files or {}) do compdb[#compdb + 1] = p end
            if h and h.collect_compdb then h.collect_compdb(ctx, opts, compdb) end
        end

        local api = {
            name = "ninja",
            priority = 215,
            markers = { "build.ninja" },
            resolve_ninja = resolve_ninja,
            all = all,
            run_recipe = run_recipe,
            run_inner = run_inner,
        }
        return {
            api = api,
            services = {
                build_systems = {
                    ninja = { name = "ninja", impl = api, priority = 215 },
                },
            },
        }
    end,
}
