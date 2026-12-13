-- Windows Scoop Channel Plugin (Boundaries #41-#45).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/scoop-cli")

        local function scoop_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.scoop then return cli.bin_map.scoop end
            if cli and cli.prefix then
                for _, n in ipairs({ "scoop.cmd", "scoop" }) do
                    local cand = util.join(cli.prefix, "bin", n)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: scoop missing from installed sys-ports/scoop-cli")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ scoop_bin(), "prefix", pkg }, { clean_env = true })
            local p = (code == 0 and out) and util.trim(out) or ""
            return (p ~= "" and fs.isdir(p)), p
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.scoop) or tostring(pkgSpec or "")
            if pkg == "" then error("channels/scoop: empty package") end
            local installed, pfx = query_installed(pkg)
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: scoop app '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                scope:exec({ scoop_bin(), "install", pkg }, { log = ctx and ctx.log, clean_env = true })
                installed, pfx = query_installed(pkg)
            end
            local owned = {}
            if installed and fs.isdir(pfx) then
                for _, rel in ipairs(fs.walk_files(pfx) or {}) do owned[#owned + 1] = util.join(pfx, rel) end
            end
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.channel = { provider = "plugins/channels/scoop", package = pkg, prefix = pfx }
            projected.system_effects = { "scoop:" .. pkg }
            return projected
        end

        local api = { name = "scoop", query = query_installed, install = install_pkg }
        return {
            api = api,
            services = {
                os_pkg_mgr = { scoop = { name = "scoop", impl = api, priority = 20 } },
                channel = { scoop = { name = "scoop", impl = api, priority = 20 } },
            },
        }
    end,
}
