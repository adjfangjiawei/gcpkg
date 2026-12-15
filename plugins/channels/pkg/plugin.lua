-- FreeBSD `pkg` Channel Plugin (Boundaries #41-#45, #64, #79).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/pkg-cli")
        local PROVIDER = "plugins/channels/pkg"
        local function pkg_bin() return ext.resolve_cli_tool(cli, "pkg", "sys-ports/pkg-cli") end

        local function normalize_ver(rawVer)
            return tostring(rawVer or ""):gsub("_%d+$", ""):gsub(",%d+$", "")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ pkg_bin(), "query", "%v", "--", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local v = util.trim(out)
            return v ~= "", v
        end

        local function snapshot_installed()
            local out, code = scope:capture({ pkg_bin(), "query", "%n" }, { clean_env = true })
            if code ~= 0 or not out then
                error("E_CHANNEL_SNAPSHOT_FAILED: pkg query %n failed (exit " .. tostring(code) .. ")")
            end
            local set = {}
            for _, line in ipairs(util.lines(out)) do
                local n = util.trim(line)
                if n ~= "" then set[n] = true end
            end
            return set
        end

        local function install_pkg(ctx, pkgSpec, opts)
            return ext.run_os_pkg_install(ctx, pkgSpec, opts, {
                provider = PROVIDER,
                lock_name = "pkg",
                spec_key = "pkg",
                label = "FreeBSD pkg",
                query = query_installed,
                snapshot = snapshot_installed,
                normalize_ver = normalize_ver,
                install_exec = function(pkg, c)
                    return scope:exec(ext.wrap_sudo(scope, { pkg_bin(), "install", "-y", "--", pkg }), {
                        log = c and c.log, check = false, clean_env = true,
                    })
                end,
                project = function(c, pkg, _, _, _, o)
                    local filesOut, fCode = scope:capture({ pkg_bin(), "info", "-l", "--", pkg }, { clean_env = true })
                    if fCode ~= 0 then error("channels/pkg: pkg info -l failed for '" .. pkg .. "'") end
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
                lock_name = "pkg",
                remove_label = "pkg delete",
                query = query_installed,
                pre_remove_check = function(pkg)
                    local vkOut, vkCode = scope:capture({ pkg_bin(), "query", "%V\t%k", "--", pkg }, { clean_env = true })
                    if vkCode ~= 0 then
                        return false, "pkg query vital/locked failed (fail-closed conservative KEEP)"
                    end
                    local vital, locked = (vkOut or ""):match("^([^\t]*)\t([^\r\n]*)")
                    if util.trim(vital or "") == "1" or util.trim(locked or "") == "1" then
                        return false, "vital/locked FreeBSD system package"
                    end
                    local rOut, rCode = scope:capture({ pkg_bin(), "query", "%rn", "--", pkg }, { clean_env = true })
                    if rCode ~= 0 or not rOut then
                        return false, "pkg query %rn failed (fail-closed conservative KEEP)"
                    end
                    local rdeps = {}
                    for _, l in ipairs(util.lines(rOut)) do
                        local t = util.trim(l)
                        if t ~= "" and t ~= pkg then rdeps[#rdeps + 1] = t end
                    end
                    if #rdeps > 0 then
                        return false, "still required by FreeBSD pkg(s): " .. table.concat(rdeps, ", ")
                    end
                    local _, simCode = scope:capture({ pkg_bin(), "delete", "-n", "--", pkg }, { clean_env = true })
                    if simCode ~= 0 then
                        return false, "pkg delete -n dry-run refused removal (conservative KEEP)"
                    end
                    return true
                end,
                remove_exec = function(pkg)
                    return scope:exec(ext.wrap_sudo(scope, { pkg_bin(), "delete", "-y", "--", pkg }), {
                        check = false, clean_env = true,
                    })
                end,
            })
        end

        local api = {
            name = "pkg",
            query = query_installed,
            probe_binding = ext.make_probe_binding("pkg", "pkg", query_installed, { normalize_ver = normalize_ver }),
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = ext.make_liveness_check(PROVIDER, "FreeBSD pkg", query_installed), priority = 10 } },
            services = {
                os_pkg_mgr = { pkg = { name = "pkg", impl = api, priority = 10 } },
                channel = { pkg = { name = "pkg", impl = api, priority = 10 } },
            },
        }
    end,
}
