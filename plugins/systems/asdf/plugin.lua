-- Common Lisp ASDF Build-System Plugin (`plugins/systems/asdf`) (Boundary #61).
-- Resolves `sbcl`/`ecl` strictly from `ports/lisp` and isolates FASL cache in `buildDir`.
local util = require("gcpkg.util")

local function lisp_escape(s)
    return tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"')
end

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

        local function resolve_lisp(implName)
            local dep = scope:dep("ports/lisp")
            local names = (implName == "ecl")
                and (isWin and { "ecl.exe", "ecl" } or { "ecl" })
                or (isWin and { "sbcl.exe", "sbcl" } or { "sbcl" })
            local bin = find_dep_bin(fs, dep, names)
            if bin then return bin end
            error("E_HOST_TOOL_FORBIDDEN: '" .. tostring(implName or "sbcl") .. "' binary not found in installed ports/lisp")
        end

        local function all(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local src = assert(o.src, "asdf.all: missing src")
            local prefix = assert(o.prefix, "asdf.all: missing prefix")
            local buildDir = o.build_dir or util.join(src, ".asdf-build")
            local cacheDir = util.join(buildDir, "cache")
            local sysDir = util.join(prefix, "share", "common-lisp", "source", o.system or "system")
            local bindir = util.join(prefix, "bin")
            fs.mkdirs(cacheDir)
            fs.mkdirs(sysDir)
            fs.mkdirs(bindir)

            local prevReg = (o.env and o.env.CL_SOURCE_REGISTRY) or ""
            local sep = util.path_sep()
            local env = util.merge(o.env or {}, {
                XDG_CACHE_HOME = cacheDir,
                CL_SOURCE_REGISTRY = src .. "//" .. (prevReg ~= "" and (sep .. prevReg) or ""),
            })
            local implName = o.impl or "sbcl"
            if o.system and o.system ~= "" then
                local lispBin = resolve_lisp(implName)
                local safeSys = lisp_escape(o.system)
                local cmd = (implName == "ecl")
                    and { lispBin, "-norc", "-eval", "(require :asdf)", "-eval", string.format('(asdf:load-system "%s")', safeSys), "-eval", "(ext:quit 0)" }
                    or { lispBin, "--non-interactive", "--no-userinit", "--no-sysinit", "--eval", "(require :asdf)", "--eval", string.format('(asdf:load-system "%s")', safeSys) }
                exec(cmd, { cwd = src, log = o.log, env = env })
            end
            fs.copy_tree(src, sysDir)
            local libdir = util.join(prefix, "lib")
            return { includes = {}, libdirs = fs.isdir(libdir) and { libdir } or {}, binaries = { bindir } }
        end

        local api = {
            name = "asdf",
            priority = 120,
            markers = {},
            all = all,
            run_recipe = function(spec, ctx, _)
                local cfg = spec.asdf or {}
                local srcDir = (ctx.options and ctx.options.source_subdir) and util.join(ctx.src, ctx.options.source_subdir)
                    or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
                return all({ src = srcDir, build_dir = ctx.build_dir, prefix = ctx.prefix, exec = ctx.exec, log = ctx.log, env = ctx.env, impl = cfg.impl, system = cfg.system or spec.name })
            end,
        }
        return { api = api, services = { build_systems = { asdf = { name = "asdf", impl = api, priority = 120 } } } }
    end,
}
