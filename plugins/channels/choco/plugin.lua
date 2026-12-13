-- Windows Chocolatey Channel Plugin (Boundaries #41-#45).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local cli = scope:dep("sys-ports/choco-cli")

        local function choco_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.choco then return cli.bin_map.choco end
            if cli and cli.prefix then
                for _, n in ipairs({ "choco.exe", "choco.cmd", "choco" }) do
                    local cand = util.join(cli.prefix, "bin", n)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: choco missing from installed sys-ports/choco-cli")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ choco_bin(), "list", "--exact", "--limit-output", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local name, ver = util.trim(out):match("^([^|]+)|(.+)$")
            return (name and name:lower() == pkg:lower()), ver
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.choco) or tostring(pkgSpec or "")
            if pkg == "" then error("channels/choco: empty package") end
            local installed, ver = query_installed(pkg)
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: choco package '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                scope:exec({ choco_bin(), "install", "-y", pkg }, { log = ctx and ctx.log, clean_env = true })
                installed, ver = query_installed(pkg)
            end
            return {
                scope = "system",
                portable = false,
                actual_version = ver,
                channel = { provider = "plugins/channels/choco", package = pkg, raw_version = ver },
                system_effects = { "choco:" .. pkg },
                includes = {}, libdirs = {}, binaries = {}, libs = {},
            }
        end

        local api = { name = "choco", query = query_installed, install = install_pkg }
        return {
            api = api,
            services = {
                os_pkg_mgr = { choco = { name = "choco", impl = api, priority = 30 } },
                channel = { choco = { name = "choco", impl = api, priority = 30 } },
            },
        }
    end,
}
