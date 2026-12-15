-- Windows Package Manager (winget) Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/winget-cli")
        local PROVIDER = "plugins/channels/winget"
        local function winget_bin()
            return ext.resolve_cli_tool(cli, { "winget.exe", "winget.cmd", "winget" }, "sys-ports/winget-cli")
        end

        local function query_installed(pkgId)
            local out, code = scope:capture({ winget_bin(), "list", "--id", pkgId, "--exact" }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            if out:find(pkgId, 1, true) then
                local esc = pkgId:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
                local ver = out:match(esc .. "%s+([%d%.%w%-]+)")
                return true, ver or "installed"
            end
            return false, nil
        end

        local function install_pkg(ctx, pkgSpec, opts)
            return ext.run_os_pkg_install(ctx, pkgSpec, opts, {
                provider = PROVIDER,
                lock_name = "winget",
                spec_key = "winget",
                label = "winget package",
                ignore_ver = "installed",
                query = query_installed,
                install_exec = function(pkgId, c)
                    return scope:exec({
                        winget_bin(), "install", "--id", pkgId, "--exact", "--silent",
                        "--accept-package-agreements", "--accept-source-agreements",
                    }, { log = c and c.log, check = false, clean_env = true })
                end,
            })
        end

        -- Boundary #79 fail-closed iron law: winget lacks a reverse-dependency graph and a
        -- bounded dry-run removal set (`actual_to_remove ⊆ approved_candidates`), so we MUST
        -- conservatively KEEP host packages instead of blindly running destructive MSI/EXE uninstallers!
        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            return ext.run_os_pkg_uninstall(ctx, pkgNames, opts, {
                provider = PROVIDER,
                lock_name = "winget",
                remove_label = "winget uninstall",
                query = query_installed,
                is_protected = function(pkgId)
                    local low = pkgId:lower()
                    if low:find("vcredist", 1, true) or low:find("microsoft.windows", 1, true) or low:find("microsoft.vclibs", 1, true) then
                        return "protected Windows system/VC++ runtime package"
                    end
                end,
                pre_remove_check = function()
                    return false, "winget lacks reverse-dependency & dry-run bounded removal proof (Boundary #79 fail-closed conservative KEEP)"
                end,
                remove_exec = function() return 1 end,
            })
        end

        local api = {
            name = "winget",
            query = query_installed,
            probe_binding = ext.make_probe_binding("winget", "winget", query_installed),
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = ext.make_liveness_check(PROVIDER, "winget package", query_installed, { ignore_ver = "installed" }), priority = 10 } },
            services = {
                os_pkg_mgr = { winget = { name = "winget", impl = api, priority = 10 } },
                channel = { winget = { name = "winget", impl = api, priority = 10 } },
            },
        }
    end,
}
