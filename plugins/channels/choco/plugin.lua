-- Windows Chocolatey Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/choco-cli")
        local PROVIDER = "plugins/channels/choco"
        local function choco_bin()
            return ext.resolve_cli_tool(cli, { "choco.exe", "choco.cmd", "choco" }, "sys-ports/choco-cli")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ choco_bin(), "list", "--local-only", "--exact", "--limit-output", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local name, ver = util.trim(out):match("^([^|]+)|(.+)$")
            return (name ~= nil and name:lower() == pkg:lower()), ver
        end

        local function snapshot_installed()
            local out, code = scope:capture({ choco_bin(), "list", "--local-only", "--limit-output" }, { clean_env = true })
            if code ~= 0 or not out then
                error("E_CHANNEL_SNAPSHOT_FAILED: choco list --local-only failed (exit " .. tostring(code) .. ")")
            end
            local set = {}
            for _, line in ipairs(util.lines(out)) do
                local name = util.trim(line):match("^([^|]+)|")
                if name and name ~= "" then set[name:lower()] = true end
            end
            return set
        end

        local function install_pkg(ctx, pkgSpec, opts)
            return ext.run_os_pkg_install(ctx, pkgSpec, opts, {
                provider = PROVIDER,
                lock_name = "choco",
                spec_key = "choco",
                label = "choco package",
                lowercase_key = true,
                query = query_installed,
                snapshot = snapshot_installed,
                install_exec = function(pkg, c)
                    return scope:exec({ choco_bin(), "install", "-y", pkg }, {
                        log = c and c.log, check = false, clean_env = true,
                    })
                end,
            })
        end

        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            return ext.run_os_pkg_uninstall(ctx, pkgNames, opts, {
                provider = PROVIDER,
                lock_name = "choco",
                lowercase_key = true,
                remove_label = "choco uninstall",
                query = query_installed,
                is_protected = function(_, pkgLow)
                    if pkgLow == "chocolatey" or pkgLow:find("vcredist", 1, true) or pkgLow:find("dotnet", 1, true) then
                        return "protected Windows/Chocolatey runtime package"
                    end
                end,
                pre_remove_check = function(pkg)
                    local _, simCode = scope:capture({ choco_bin(), "uninstall", "--whatif", "-y", pkg }, { clean_env = true })
                    if simCode ~= 0 then
                        return false, "choco uninstall --whatif refused removal (fail-closed conservative KEEP)"
                    end
                    return true
                end,
                remove_exec = function(pkg)
                    return scope:exec({ choco_bin(), "uninstall", "-y", pkg }, { check = false, clean_env = true })
                end,
            })
        end

        local api = {
            name = "choco",
            query = query_installed,
            probe_binding = ext.make_probe_binding("choco", "choco", query_installed),
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = ext.make_liveness_check(PROVIDER, "choco package", query_installed), priority = 10 } },
            services = {
                os_pkg_mgr = { choco = { name = "choco", impl = api, priority = 30 } },
                channel = { choco = { name = "choco", impl = api, priority = 30 } },
            },
        }
    end,
}
