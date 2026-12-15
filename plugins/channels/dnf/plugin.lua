-- Fedora / RHEL / Rocky DNF Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/dnf-cli")
        local PROVIDER = "plugins/channels/dnf"
        local function tool(name) return ext.resolve_cli_tool(cli, name, "sys-ports/dnf-cli") end

        local PROTECTED_RPMS = {
            glibc = true, systemd = true, rpm = true, dnf = true, bash = true,
            filesystem = true, coreutils = true, sudo = true, ["basesystem"] = true,
        }

        local function query_installed(pkg)
            local out, code = scope:capture({ tool("rpm"), "-q", "--qf", "%{VERSION}\n", "--", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local first = util.lines(out)[1] or ""
            return first ~= "", util.trim(first)
        end

        local function snapshot_installed()
            local out, code = scope:capture({ tool("rpm"), "-qa", "--qf", "%{NAME}\n" }, { clean_env = true })
            if code ~= 0 or not out then
                error("E_CHANNEL_SNAPSHOT_FAILED: rpm -qa failed (exit " .. tostring(code) .. ")")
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
                lock_name = "dnf",
                spec_key = "dnf",
                label = "dnf package",
                query = query_installed,
                snapshot = snapshot_installed,
                install_exec = function(pkg, c)
                    return scope:exec(ext.wrap_sudo(scope, { tool("dnf"), "install", "-y", "--", pkg }), {
                        log = c and c.log, check = false, clean_env = true,
                    })
                end,
                project = function(c, pkg, _, _, _, o)
                    local filesOut, fCode = scope:capture({ tool("rpm"), "-ql", "--", pkg }, { clean_env = true })
                    if fCode ~= 0 then error("channels/dnf: rpm -ql failed for '" .. pkg .. "'") end
                    return ext.project_package_files(c, util.lines(filesOut or ""), o)
                end,
            })
        end

        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            return ext.run_os_pkg_uninstall(ctx, pkgNames, opts, {
                provider = PROVIDER,
                lock_name = "dnf",
                remove_label = "dnf remove",
                query = query_installed,
                is_protected = function(pkg)
                    if PROTECTED_RPMS[pkg] then return "protected core system RPM" end
                end,
                pre_remove_check = function(pkg)
                    local rdeps, seenR, queryFailed = {}, {}, false
                    local function check_cap(cap)
                        local reqOut, reqCode = scope:capture({ tool("rpm"), "-q", "--qf", "%{NAME}\n", "--whatrequires", "--", cap }, {
                            env = { LC_ALL = "C" }, clean_env = true,
                        })
                        if reqCode == 0 and reqOut then
                            for _, line in ipairs(util.lines(reqOut)) do
                                local r = util.trim(line)
                                if r ~= "" and r ~= pkg and not seenR[r] then
                                    seenR[r] = true; rdeps[#rdeps + 1] = r
                                end
                            end
                        elseif not (reqOut and tostring(reqOut):find("no package requires", 1, true)) then
                            queryFailed = true
                        end
                    end
                    check_cap(pkg)
                    local provOut, provCode = scope:capture({ tool("rpm"), "-q", "--provides", "--", pkg }, {
                        env = { LC_ALL = "C" }, clean_env = true,
                    })
                    if provCode ~= 0 or not provOut then
                        queryFailed = true
                    else
                        for _, line in ipairs(util.lines(provOut)) do
                            local cap = util.trim(line):match("^([^%s=<>]+)")
                            if cap and cap ~= "" and cap ~= pkg then check_cap(cap) end
                        end
                    end
                    if queryFailed then return false, "rpm reverse-dependency query failed (fail-closed conservative KEEP)" end
                    if #rdeps > 0 then return false, "still required by host RPM(s): " .. table.concat(rdeps, ", ") end
                    local _, simCode = scope:capture({ tool("rpm"), "-e", "--test", "--", pkg }, {
                        env = { LC_ALL = "C" }, clean_env = true,
                    })
                    if simCode ~= 0 then return false, "rpm -e --test refused removal (conservative KEEP)" end
                    return true
                end,
                remove_exec = function(pkg)
                    return scope:exec(ext.wrap_sudo(scope, { tool("dnf"), "remove", "-y", "--noautoremove", "--", pkg }), {
                        check = false, clean_env = true,
                    })
                end,
            })
        end

        local api = {
            name = "dnf",
            query = query_installed,
            probe_binding = ext.make_probe_binding("dnf", "dnf", query_installed),
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = ext.make_liveness_check(PROVIDER, "dnf package", query_installed), priority = 10 } },
            services = {
                os_pkg_mgr = { dnf = { name = "dnf", impl = api, priority = 20 } },
                channel = { dnf = { name = "dnf", impl = api, priority = 20 } },
            },
        }
    end,
}
