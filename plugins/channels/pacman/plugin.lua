-- Arch Linux Pacman Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/pacman-cli")
        local PROVIDER = "plugins/channels/pacman"
        local function pac_bin() return ext.resolve_cli_tool(cli, "pacman", "sys-ports/pacman-cli") end

        local PROTECTED_PKGS = {
            base = true, glibc = true, systemd = true, pacman = true, bash = true,
            coreutils = true, filesystem = true, sudo = true, linux = true,
        }

        local function normalize_ver(rawVer)
            return tostring(rawVer or ""):gsub("^%d+:", ""):gsub("%-%d+$", "")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ pac_bin(), "-Q", "--", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local _, ver = util.trim(out):match("^(%S+)%s+(%S+)")
            return ver ~= nil, ver
        end

        local function snapshot_installed()
            local out, code = scope:capture({ pac_bin(), "-Qq" }, { clean_env = true })
            if code ~= 0 or not out then
                error("E_CHANNEL_SNAPSHOT_FAILED: pacman -Qq failed (exit " .. tostring(code) .. ")")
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
                lock_name = "pacman",
                spec_key = "pacman",
                label = "pacman package",
                query = query_installed,
                snapshot = snapshot_installed,
                normalize_ver = normalize_ver,
                install_exec = function(pkg, c)
                    return scope:exec(ext.wrap_sudo(scope, { pac_bin(), "-S", "--needed", "--noconfirm", "--", pkg }), {
                        log = c and c.log, check = false, clean_env = true,
                    })
                end,
                project = function(c, pkg, _, _, _, o)
                    local filesOut, fCode = scope:capture({ pac_bin(), "-Qlq", "--", pkg }, { clean_env = true })
                    if fCode ~= 0 then error("channels/pacman: pacman -Qlq failed for '" .. pkg .. "'") end
                    return ext.project_package_files(c, util.lines(filesOut or ""), o)
                end,
            })
        end

        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            return ext.run_os_pkg_uninstall(ctx, pkgNames, opts, {
                provider = PROVIDER,
                lock_name = "pacman",
                remove_label = "pacman -R",
                query = query_installed,
                is_protected = function(pkg)
                    if PROTECTED_PKGS[pkg] then return "protected core Arch system package" end
                end,
                pre_remove_check = function(pkg)
                    local qiOut, qiCode = scope:capture({ pac_bin(), "-Qi", "--", pkg }, {
                        env = { LC_ALL = "C" }, clean_env = true,
                    })
                    if qiCode ~= 0 or not qiOut then
                        return false, "pacman -Qi failed (fail-closed conservative KEEP)"
                    end
                    local groupsLine = qiOut:match("Groups%s*:%s*([^\r\n]+)") or ""
                    local reqLine = qiOut:match("Required By%s*:%s*([^\r\n]+)") or ""
                    if groupsLine:find("base", 1, true) then
                        return false, "member of Arch 'base' group"
                    end
                    local reqTrim = util.trim(reqLine)
                    if reqTrim ~= "" and reqTrim ~= "None" then
                        return false, "still required by Arch pkg(s): " .. reqTrim
                    end
                    local _, simCode = scope:capture({ pac_bin(), "-Rp", "--", pkg }, { clean_env = true })
                    if simCode ~= 0 then
                        return false, "pacman -Rp dry-run refused removal (conservative KEEP)"
                    end
                    return true
                end,
                remove_exec = function(pkg)
                    return scope:exec(ext.wrap_sudo(scope, { pac_bin(), "-R", "--noconfirm", "--", pkg }), {
                        check = false, clean_env = true,
                    })
                end,
            })
        end

        local api = {
            name = "pacman",
            query = query_installed,
            probe_binding = ext.make_probe_binding("pacman", "pacman", query_installed, { normalize_ver = normalize_ver }),
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = ext.make_liveness_check(PROVIDER, "pacman package", query_installed), priority = 10 } },
            services = {
                os_pkg_mgr = { pacman = { name = "pacman", impl = api, priority = 25 } },
                channel = { pacman = { name = "pacman", impl = api, priority = 25 } },
            },
        }
    end,
}
