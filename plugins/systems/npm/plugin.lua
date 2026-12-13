-- npm / Node.js Build-System Plugin (Boundary #61: Hermetic --offline Default + Explicit ports/nodejs).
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

        local function resolve_npm(o)
            if o and type(o.npm) == "string" and o.npm ~= "" then return o.npm end
            local bin = find_dep_bin(fs, scope:dep("ports/nodejs"),
                isWin and { "npm.cmd", "npm.exe", "npm" } or { "npm" })
            if bin then return bin end
            error("E_HOST_TOOL_FORBIDDEN: npm binary not found in installed ports/nodejs")
        end

        local function copy_tree_skip(src, dst)
            fs.mkdirs(dst)
            for _, name in ipairs(fs.listdir(src) or {}) do
                if name ~= ".git" and name ~= ".npm-cache" then
                    local s = util.join(src, name)
                    local d = util.join(dst, name)
                    if fs.isdir(s) then copy_tree_skip(s, d)
                    elseif fs.isfile(s) then fs.copy(s, d) end
                end
            end
        end

        local function all(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local src = assert(o.src, "npm.all: missing src")
            local prefix = assert(o.prefix, "npm.all: missing prefix")
            local cacheDir = util.join(o.build_dir or src, ".npm-cache")
            fs.mkdirs(prefix)
            fs.mkdirs(cacheDir)

            local env = util.merge(o.env or {}, {
                npm_config_audit = "false",
                npm_config_fund = "false",
                npm_config_update_notifier = "false",
                npm_config_cache = cacheDir,
                npm_config_prefix = prefix,
            })
            if o.allow_network_build ~= true then
                env.npm_config_offline = "true"
            end

            if o.mode == "copy" then
                local pkgDir = util.join(prefix, "lib", "node_modules", o.package_name or o.name or "pkg")
                copy_tree_skip(src, pkgDir)
            else
                local cmd = { resolve_npm(o), "install", "--global", "--prefix", prefix, "--no-audit", "--no-fund" }
                if o.allow_network_build ~= true then
                    cmd[#cmd + 1] = "--offline"
                end
                for _, a in ipairs(o.args or {}) do cmd[#cmd + 1] = tostring(a) end
                cmd[#cmd + 1] = src
                exec(cmd, { cwd = src, log = o.log, env = env })
            end

            local bindir = util.join(prefix, "bin")
            return {
                includes = {},
                libdirs = {},
                binaries = fs.isdir(bindir) and { bindir } or {},
            }
        end

        local function run_recipe(spec, ctx, h)
            local opt = ctx.options or {}
            local mopts = ctx.manifest_options or {}
            local cfg = spec.npm or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
            local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args or {}, mopts.override_args or {})
            return all({
                name = spec.name,
                src = srcDir,
                build_dir = ctx.build_dir,
                prefix = ctx.prefix,
                exec = ctx.exec,
                log = ctx.log,
                env = ctx.env,
                args = h.apply_args(rawArgs, opt),
                npm = cfg.npm,
                mode = cfg.mode,
                package_name = cfg.package_name,
                allow_network_build = opt.allow_network_build or ctx.allow_network_build,
            })
        end

        local api = {
            name = "npm",
            priority = 70,
            markers = { "package.json" },
            resolve_npm = resolve_npm,
            all = all,
            run_recipe = run_recipe,
        }
        return {
            api = api,
            services = {
                build_systems = {
                    npm = { name = "npm", impl = api, priority = 70 },
                },
            },
        }
    end,
}
