-- Homebrew Channel Plugin (Boundaries #41-#45, #79).
-- Homebrew installs every formula into its own isolated Cellar prefix (`brew --prefix <pkg>`),
-- which we project cleanly into `<ctx.prefix>` without ever leaking `/opt/homebrew/include`!
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/brew-cli")
        local PROVIDER = "plugins/channels/brew"
        local function brew_bin() return ext.resolve_cli_tool(cli, "brew", "sys-ports/brew-cli") end

        local function normalize_ver(rawVer)
            return tostring(rawVer or ""):gsub("_%d+$", "")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ brew_bin(), "list", "--versions", "--", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local toks = util.split(util.trim(out))
            local ver = (#toks >= 2) and toks[#toks] or nil
            return ver ~= nil, ver
        end

        local function snapshot_installed()
            local out, code = scope:capture({ brew_bin(), "list", "--formula", "-1" }, { clean_env = true })
            if code ~= 0 or not out then
                error("E_CHANNEL_SNAPSHOT_FAILED: brew list --formula -1 failed (exit " .. tostring(code) .. ")")
            end
            local set = {}
            for _, line in ipairs(util.lines(out)) do
                local n = util.trim(line)
                if n ~= "" then set[n] = true end
            end
            return set
        end

        local function install_pkg(ctx, pkgSpec, opts)
            local cellarOrigin = nil
            return ext.run_os_pkg_install(ctx, pkgSpec, opts, {
                provider = PROVIDER,
                lock_name = "brew",
                spec_key = "brew",
                label = "Homebrew formula",
                query = query_installed,
                snapshot = snapshot_installed,
                normalize_ver = normalize_ver,
                install_exec = function(pkg, c)
                    return scope:exec({ brew_bin(), "install", "--", pkg }, {
                        log = c and c.log, check = false, clean_env = true,
                    })
                end,
                project = function(c, pkg, _, _, _, o)
                    local pfxOut, pCode = scope:capture({ brew_bin(), "--prefix", "--", pkg }, { clean_env = true })
                    local cellar = (pCode == 0 and pfxOut) and util.trim(pfxOut) or nil
                    if not cellar or not fs.isdir(cellar) then
                        error("channels/brew: cannot locate Cellar prefix for '" .. pkg .. "'")
                    end
                    cellarOrigin = cellar
                    local owned = {}
                    for _, rel in ipairs(fs.walk_files(cellar) or {}) do
                        owned[#owned + 1] = util.join(cellar, rel)
                    end
                    return ext.project_package_files(c, owned, o)
                end,
                format_origin = function(pkg, rawVer)
                    return cellarOrigin or ("brew:" .. pkg .. "=" .. tostring(rawVer))
                end,
            })
        end

        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            return ext.run_os_pkg_uninstall(ctx, pkgNames, opts, {
                provider = PROVIDER,
                lock_name = "brew",
                remove_label = "brew uninstall",
                query = query_installed,
                pre_remove_check = function(pkg)
                    local usesOut, uCode = scope:capture({ brew_bin(), "uses", "--installed", "--", pkg }, { clean_env = true })
                    if uCode ~= 0 or not usesOut then
                        return false, "brew uses --installed failed (fail-closed conservative KEEP)"
                    end
                    local rdeps = {}
                    for _, l in ipairs(util.lines(usesOut)) do
                        local t = util.trim(l)
                        if t ~= "" and t ~= pkg then rdeps[#rdeps + 1] = t end
                    end
                    if #rdeps > 0 then
                        return false, "still required by Homebrew formula(e): " .. table.concat(rdeps, ", ")
                    end
                    return true
                end,
                remove_exec = function(pkg)
                    return scope:exec({ brew_bin(), "uninstall", "--", pkg }, { check = false, clean_env = true })
                end,
            })
        end

        local api = {
            name = "brew",
            query = query_installed,
            probe_binding = ext.make_probe_binding("brew", "brew", query_installed, { normalize_ver = normalize_ver }),
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = ext.make_liveness_check(PROVIDER, "brew formula", query_installed), priority = 10 } },
            services = {
                os_pkg_mgr = { brew = { name = "brew", impl = api, priority = 10 } },
                channel = { brew = { name = "brew", impl = api, priority = 10 } },
            },
        }
    end,
}
