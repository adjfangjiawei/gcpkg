-- Alpine Linux APK Channel Plugin (Boundaries #41-#45, #79).
-- NOTE: In Alpine `apk`, `-r` is reverse dependencies (required-by) and `-R` is forward dependencies!
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/apk-cli")
        local PROVIDER = "plugins/channels/apk"
        local function apk_bin() return ext.resolve_cli_tool(cli, "apk", "sys-ports/apk-cli") end

        local PROTECTED_APKS = {
            ["alpine-baselayout"] = true, ["alpine-keys"] = true, ["apk-tools"] = true,
            musl = true, busybox = true, ["ca-certificates-bundle"] = true, ["scanelf"] = true,
        }

        local function normalize_ver(rawVer)
            return tostring(rawVer or ""):gsub("%-r%d+$", "")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ apk_bin(), "info", "-v", "-e", "--", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local line = util.trim(util.lines(out)[1] or "")
            local esc = pkg:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
            local ver = line:match("^" .. esc .. "%-(.+)$")
            return ver ~= nil, ver
        end

        local function snapshot_installed()
            local out, code = scope:capture({ apk_bin(), "info" }, { clean_env = true })
            if code ~= 0 or not out then
                error("E_CHANNEL_SNAPSHOT_FAILED: apk info failed (exit " .. tostring(code) .. ")")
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
                lock_name = "apk",
                spec_key = "apk",
                label = "apk package",
                query = query_installed,
                snapshot = snapshot_installed,
                normalize_ver = normalize_ver,
                install_exec = function(pkg, c)
                    return scope:exec(ext.wrap_sudo(scope, { apk_bin(), "add", "--no-cache", "--", pkg }), {
                        log = c and c.log, check = false, clean_env = true,
                    })
                end,
                project = function(c, pkg, _, _, _, o)
                    local filesOut, fCode = scope:capture({ apk_bin(), "info", "-L", "--", pkg }, { clean_env = true })
                    if fCode ~= 0 then error("channels/apk: apk info -L failed for '" .. pkg .. "'") end
                    local owned = {}
                    for _, line in ipairs(util.lines(filesOut or "")) do
                        local t = util.trim(line)
                        if t ~= "" and not t:match("contains:$") then
                            owned[#owned + 1] = (t:sub(1, 1) == "/") and t or ("/" .. t)
                        end
                    end
                    return ext.project_package_files(c, owned, o)
                end,
            })
        end

        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            return ext.run_os_pkg_uninstall(ctx, pkgNames, opts, {
                provider = PROVIDER,
                lock_name = "apk",
                remove_label = "apk del",
                query = query_installed,
                is_protected = function(pkg)
                    if PROTECTED_APKS[pkg] then return "protected core Alpine system package" end
                end,
                pre_remove_check = function(pkg)
                    -- `-r` = reverse dependencies (required-by), NEVER `-R`!
                    local rOut, rCode = scope:capture({ apk_bin(), "info", "-r", "--", pkg }, { clean_env = true })
                    if rCode ~= 0 or not rOut then
                        return false, "apk info -r failed (fail-closed conservative KEEP)"
                    end
                    local rdeps = {}
                    for _, line in ipairs(util.lines(rOut)) do
                        local t = util.trim(line)
                        if t ~= "" and not t:match("is required by:$") and t ~= pkg then
                            rdeps[#rdeps + 1] = t
                        end
                    end
                    if #rdeps > 0 then
                        return false, "still required by Alpine pkg(s): " .. table.concat(rdeps, ", ")
                    end
                    local simOut, simCode = scope:capture({ apk_bin(), "del", "--simulate", "--no-network", "--", pkg }, { clean_env = true })
                    if simCode ~= 0 then
                        return false, "apk del --simulate refused removal (conservative KEEP)"
                    end
                    for _, line in ipairs(util.lines(simOut or "")) do
                        local rem = line:match("Purging%s+([^%s%(]+)")
                        if rem and rem ~= pkg then
                            return false, "apk del --simulate would remove unapproved pkg '" .. rem .. "' (Boundary #79 KEEP)"
                        end
                    end
                    return true
                end,
                remove_exec = function(pkg)
                    return scope:exec(ext.wrap_sudo(scope, { apk_bin(), "del", "--no-network", "--", pkg }), {
                        check = false, clean_env = true,
                    })
                end,
            })
        end

        local api = {
            name = "apk",
            query = query_installed,
            probe_binding = ext.make_probe_binding("apk", "apk", query_installed, { normalize_ver = normalize_ver }),
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = ext.make_liveness_check(PROVIDER, "apk package", query_installed), priority = 10 } },
            services = {
                os_pkg_mgr = { apk = { name = "apk", impl = api, priority = 30 } },
                channel = { apk = { name = "apk", impl = api, priority = 30 } },
            },
        }
    end,
}
