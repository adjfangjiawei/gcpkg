-- Haskell Cabal Build-System Plugin (`plugins/systems/cabal`) (Boundary #61: Hermetic --offline Default).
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
        local tc = scope:use("plugins/toolchain/c-toolchain")
        local isWin = (util.path_sep() == ";")

        local function resolve_cabal(o)
            if o and type(o.cabal) == "string" and o.cabal ~= "" then return o.cabal end
            local bin = find_dep_bin(fs, scope:dep("ports/haskell"), isWin and { "cabal.exe", "cabal" } or { "cabal" })
            if bin then return bin end
            error("E_HOST_TOOL_FORBIDDEN: cabal binary not found in installed ports/haskell")
        end

        local function all(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local src = assert(o.src, "cabal.all: missing src")
            local prefix = assert(o.prefix, "cabal.all: missing prefix")
            local buildDir = o.build_dir or util.join(src, "dist-newstyle")
            local cabalDir = util.join(buildDir, ".cabal")
            local bindir = util.join(prefix, "bin")
            local libdir = util.join(prefix, "lib")
            fs.mkdirs(cabalDir)
            fs.mkdirs(bindir)
            fs.mkdirs(libdir)

            local env = util.merge(o.env or {}, { CABAL_DIR = (o.env and o.env.CABAL_DIR) or cabalDir })
            local cmd = {
                resolve_cabal(o), "v2-install",
                "--builddir=" .. buildDir,
                "--installdir=" .. bindir,
                "--install-method=copy",
                "--overwrite-policy=always",
            }
            if o.allow_network_build ~= true then
                cmd[#cmd + 1] = "--offline"
            end
            local lld = tc.linker()
            if lld and lld:lower():find("lld", 1, true) then
                cmd[#cmd + 1] = "--ghc-option=-optl-fuse-ld=" .. lld
            end
            for _, a in ipairs(o.args or {}) do cmd[#cmd + 1] = tostring(a) end
            exec(cmd, { cwd = src, log = o.log, env = env })
            return { includes = {}, libdirs = { libdir }, binaries = { bindir } }
        end

        local api = {
            name = "cabal",
            priority = 90,
            markers = { "cabal.project" },
            all = all,
            run_recipe = function(spec, ctx, h)
                local opt = ctx.options or {}
                local cfg = spec.cabal or {}
                local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir) or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
                return all({
                    src = srcDir, build_dir = ctx.build_dir, prefix = ctx.prefix,
                    exec = ctx.exec, log = ctx.log, env = ctx.env,
                    args = h.apply_args(util.concat(util.deepcopy(cfg.args or {}), h.feature_args or {}), opt),
                    cabal = cfg.cabal,
                    allow_network_build = opt.allow_network_build or ctx.allow_network_build,
                })
            end,
        }
        return { api = api, services = { build_systems = { cabal = { name = "cabal", impl = api, priority = 90 } } } }
    end,
}
