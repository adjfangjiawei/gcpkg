-- Node.js / npm build adapter. Installs JavaScript/TypeScript packages or
-- CLI tools into <prefix> using the self-contained `nodejs` gcpkg tool port,
-- keeping npm's cache inside the build directory so nothing touches $HOME.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

function M.all(o)
    local exec = o.exec or gcpkg.exec
    local npm = o.npm or "npm"
    local src = o.src
    local prefix = o.prefix
    local cacheDir = util.join(o.build_dir or src, ".npm-cache")
    fs.mkdirs(prefix)
    fs.mkdirs(cacheDir)

    local env = util.merge(o.env or {}, {
        npm_config_cache = cacheDir,
        npm_config_prefix = prefix,
        npm_config_audit = "false",
        npm_config_fund = "false",
        npm_config_update_notifier = "false",
    })

    if o.mode == "copy" then
        local pkgDir = util.join(prefix, "lib", "node_modules", o.package_name or o.name or "pkg")
        fs.mkdirs(pkgDir)
        exec({ "cp", "-a", src .. "/.", pkgDir .. "/" }, { cwd = src, log = o.log, env = env })
    else
        local cmd = { npm, "install", "--global", "--prefix", prefix }
        for _, a in ipairs(o.args or {}) do
            cmd[#cmd + 1] = tostring(a)
        end
        cmd[#cmd + 1] = src
        exec(cmd, { cwd = src, log = o.log, env = env })
    end

    return {
        includes = {},
        libdirs = { util.join(prefix, "lib", "node_modules") },
        binaries = { util.join(prefix, "bin") },
    }
end

-- Recipe plugin entrypoint: invoked generically by the gcpkg microkernel (`recipe.lua`).
function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.npm or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args, mopts.override_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    return M.all {
        name = spec.name, src = srcDir, build_dir = ctx.build_dir,
        prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
        env = ctx.env, args = args, npm = cfg.npm, mode = cfg.mode,
        package_name = cfg.package_name,
    }
end

return M
