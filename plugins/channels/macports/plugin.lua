-- macOS MacPorts Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/macports-cli")
        local PROVIDER = "plugins/channels/macports"
        local function port_bin() return ext.resolve_cli_tool(cli, "port", "sys-ports/macports-cli") end

        local function normalize_ver(rawVer)
            return tostring(rawVer or ""):gsub("_%d+$", "")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ port_bin(), "installed", "active", "and", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local ver = out:match("@([%d%.%w%-]+)")
            return (ver ~= nil and out:find("(active)", 1, true) ~= nil), ver
        end

        local function snapshot_installed()
            local out, code = scope:capture({ port_bin(), "-q", "installed", "active" }, { clean_env = true })
            if code ~= 0 or not out then
                error("E_CHANNEL_SNAPSHOT_FAILED: port -q installed active failed (exit " .. tostring(code) .. ")")
            end
            local set = {}
            for _, line in ipairs(util.lines(out)) do
                local n = util.trim(line):match("^(%S+)")
                if n and n ~= "" then set[n] = true end
            end
            return set
        end

        local function install_pkg(ctx, pkgSpec, opts)
            return ext.run_os_pkg_install(ctx, pkgSpec, opts, {
                provider = PROVIDER,
                lock_name = "macports",
                spec_key = "macports",
                label = "MacPorts port",
                query = query_installed,
                snapshot = snapshot_installed,
                normalize_ver = normalize_ver,
                install_exec = function(pkg, c)
                    return scope:exec(ext.wrap_sudo(scope, { port_bin(), "install", pkg }), {
                        log = c and c.log, check = false, clean_env = true,
                    })
                end,
                project = function(c, pkg, _, _, _, o)
                    local filesOut, fCode = scope:capture({ port_bin(), "contents", pkg }, { clean_env = true })
                    if fCode ~= 0 then error("channels/macports: port contents failed for '" .. pkg .. "'") end
                    local owned = {}
                    for _, line in ipairs(util.lines(filesOut or "")) do
                        local t = util.trim(line)
                        if t:sub(1, 1) == "/" then owned[#owned + 1] = t end
                    end
                    return ext.project_package_files(c, owned, o)
                end,
            })
        end

        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            return ext.run_os_pkg_uninstall(ctx, pkgNames, opts, {
                provider = PROVIDER,
                lock_name = "macports",
                remove_label = "port uninstall",
                query = query_installed,
                pre_remove_check = function(pkg)
                    local rOut, rCode = scope:capture({ port_bin(), "-q", "dependents", pkg }, { clean_env = true })
                    if rCode ~= 0 or not rOut then
                        return false, "port dependents query failed (fail-closed conservative KEEP)"
                    end
                    local rdeps = {}
                    for _, l in ipairs(util.lines(rOut)) do
                        local t = util.trim(l)
                        if t ~= "" and not t:find("has no dependents", 1, true) and t ~= pkg then
                            rdeps[#rdeps + 1] = t
                        end
                    end
                    if #rdeps > 0 then
                        return false, "still required by MacPorts port(s): " .. table.concat(rdeps, ", ")
                    end
                    local _, simCode = scope:capture({ port_bin(), "-y", "uninstall", pkg }, { clean_env = true })
                    if simCode ~= 0 then
                        return false, "port -y uninstall dry-run refused removal (conservative KEEP)"
                    end
                    return true
                end,
                remove_exec = function(pkg)
                    return scope:exec(ext.wrap_sudo(scope, { port_bin(), "uninstall", pkg }), {
                        check = false, clean_env = true,
                    })
                end,
            })
        end

        local api = {
            name = "macports",
            query = query_installed,
            probe_binding = ext.make_probe_binding("macports", "macports", query_installed, { normalize_ver = normalize_ver }),
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = ext.make_liveness_check(PROVIDER, "MacPorts port", query_installed), priority = 10 } },
            services = {
                os_pkg_mgr = { macports = { name = "macports", impl = api, priority = 20 } },
                channel = { macports = { name = "macports", impl = api, priority = 20 } },
            },
        }
    end,
}
