-- macOS MacPorts Channel Plugin (Boundaries #41-#45).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/macports-cli")

        local function port_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.port then return cli.bin_map.port end
            if cli and cli.prefix then
                local cand = util.join(cli.prefix, "bin", "port")
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: port missing from installed sys-ports/macports-cli")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ port_bin(), "installed", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local ver = out:match("@([%d%.%w%-]+)")
            return (ver ~= nil and out:find("(active)", 1, true) ~= nil), ver
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.macports) or tostring(pkgSpec or "")
            if pkg == "" then error("channels/macports: empty port name") end
            local installed, ver = query_installed(pkg)
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: MacPorts port '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                scope:exec({ port_bin(), "install", pkg }, { log = ctx and ctx.log, clean_env = true })
                installed, ver = query_installed(pkg)
            end
            local filesOut = scope:capture({ port_bin(), "contents", pkg }, { clean_env = true })
            local owned = {}
            for _, line in ipairs(util.lines(filesOut or "")) do
                local t = util.trim(line)
                if t:sub(1, 1) == "/" then owned[#owned + 1] = t end
            end
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.actual_version = ver
            projected.channel = { provider = "plugins/channels/macports", package = pkg, raw_version = ver }
            projected.system_effects = { "macports:" .. pkg }
            return projected
        end

        local api = { name = "macports", query = query_installed, install = install_pkg }
        return {
            api = api,
            services = {
                os_pkg_mgr = { macports = { name = "macports", impl = api, priority = 20 } },
                channel = { macports = { name = "macports", impl = api, priority = 20 } },
            },
        }
    end,
}
