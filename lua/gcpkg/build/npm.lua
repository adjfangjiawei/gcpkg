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

return M
