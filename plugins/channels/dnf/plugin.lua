-- Fedora / RHEL / Rocky DNF Channel Plugin (Boundaries #41-#45, #79).
return {
    init = function(scope, _)
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/dnf-cli")
        local PROVIDER = "plugins/channels/dnf"
        local function tool(name) return ext.resolve_cli_tool(cli, name, "sys-ports/dnf-cli") end
        local rpm = ext.make_rpm_helpers(scope, tool, "dnf")

        local PROTECTED_RPMS = {
            glibc = true, systemd = true, rpm = true, dnf = true, bash = true,
            filesystem = true, coreutils = true, sudo = true, ["basesystem"] = true,
        }

        local function install_pkg(ctx, pkgSpec, opts)
            return ext.run_os_pkg_install(ctx, pkgSpec, opts, {
                provider = PROVIDER,
                lock_name = "dnf",
                spec_key = "dnf",
                label = "dnf package",
                query = rpm.query,
                snapshot = rpm.snapshot,
                install_exec = function(pkg, c)
                    return scope:exec(ext.wrap_sudo(scope, { tool("dnf"), "install", "-y", "--", pkg }), {
                        log = c and c.log, check = false, clean_env = true,
                    })
                end,
                project = rpm.project,
            })
        end

        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            return ext.run_os_pkg_uninstall(ctx, pkgNames, opts, {
                provider = PROVIDER,
                lock_name = "dnf",
                remove_label = "dnf remove",
                query = rpm.query,
                is_protected = function(pkg)
                    if PROTECTED_RPMS[pkg] then return "protected core system RPM" end
                end,
                pre_remove_check = function(pkg)
                    local okR, whyR = rpm.check_rdeps(pkg)
                    if not okR then return false, whyR end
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
            query = rpm.query,
            probe_binding = ext.make_probe_binding("dnf", "dnf", rpm.query),
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = ext.make_liveness_check(PROVIDER, "dnf package", rpm.query), priority = 10 } },
            services = {
                os_pkg_mgr = { dnf = { name = "dnf", impl = api, priority = 20 } },
                channel = { dnf = { name = "dnf", impl = api, priority = 20 } },
            },
        }
    end,
}
