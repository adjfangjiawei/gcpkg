-- Windows Scoop Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")
local json = require("gcpkg.json")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/scoop-cli")
        local PROVIDER = "plugins/channels/scoop"
        local function scoop_bin()
            return ext.resolve_cli_tool(cli, { "scoop.cmd", "scoop" }, "sys-ports/scoop-cli")
        end

        local function read_scoop_ver(pfx)
            local mf = util.join(pfx, "manifest.json")
            if fs.isfile(mf) then
                local ok, doc = pcall(json.decode, fs.read(mf) or "")
                if ok and type(doc) == "table" and type(doc.version) == "string" and doc.version ~= "" then
                    return doc.version
                end
            end
            return nil
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ scoop_bin(), "prefix", pkg }, { clean_env = true })
            local p = (code == 0 and out) and util.trim(out) or ""
            if p == "" or not fs.isdir(p) then return false, nil, nil end
            return true, read_scoop_ver(p) or "installed", p
        end

        local PROTECTED_SCOOP = { scoop = true, git = true, ["7zip"] = true }

        local function snapshot_installed()
            local out, code = scope:capture({ scoop_bin(), "export" }, { clean_env = true })
            if code ~= 0 or not out then
                error("E_CHANNEL_SNAPSHOT_FAILED: scoop export failed (exit " .. tostring(code) .. ")")
            end
            local ok, doc = pcall(json.decode, out)
            if not ok or type(doc) ~= "table" or type(doc.apps) ~= "table" then
                error("E_CHANNEL_SNAPSHOT_FAILED: scoop export returned non-JSON payload")
            end
            local set = {}
            for _, app in ipairs(doc.apps) do
                if type(app) == "table" and type(app.Name) == "string" and app.Name ~= "" then
                    set[app.Name:lower()] = true
                end
            end
            return set
        end

        local function install_pkg(ctx, pkgSpec, opts)
            return ext.run_os_pkg_install(ctx, pkgSpec, opts, {
                provider = PROVIDER,
                lock_name = "scoop",
                spec_key = "scoop",
                label = "scoop app",
                lowercase_key = true,
                ignore_ver = "installed",
                install_err_prefix = "channels/scoop: ",
                query = query_installed,
                snapshot = snapshot_installed,
                install_exec = function(pkg, c)
                    return scope:exec({ scoop_bin(), "install", pkg }, {
                        log = c and c.log, check = false, clean_env = true,
                    })
                end,
                project = function(c, _, _, _, pfx, o)
                    local owned = {}
                    if pfx and fs.isdir(pfx) then
                        for _, rel in ipairs(fs.walk_files(pfx) or {}) do owned[#owned + 1] = util.join(pfx, rel) end
                    end
                    return ext.project_package_files(c, owned, util.merge({ project_root_exes = true }, o))
                end,
                format_origin = function(pkg, _, pfx) return pfx or ("scoop:" .. pkg) end,
                extra_channel_fields = function(_, _, pfx) return { prefix = pfx } end,
            })
        end

        local function find_scoop_rdeps(targetPkg, targetPfx)
            local rdeps = {}
            local appsDir = targetPfx and util.dirname(util.dirname(targetPfx)) or nil
            if not appsDir or not fs.isdir(appsDir) then return nil, "cannot locate Scoop apps dir for rdepends scan" end
            local okL, apps = pcall(fs.listdir, appsDir)
            if not okL or type(apps) ~= "table" then return nil, "cannot list Scoop apps dir" end
            local tLow = targetPkg:lower()
            for _, appName in ipairs(apps) do
                if appName:lower() ~= tLow then
                    local mf = util.join(appsDir, appName, "current", "manifest.json")
                    if fs.isfile(mf) then
                        local okJ, doc = pcall(json.decode, fs.read(mf) or "")
                        if okJ and type(doc) == "table" and doc.depends then
                            local deps = type(doc.depends) == "table" and doc.depends or { doc.depends }
                            for _, d in ipairs(deps) do
                                local dn = tostring(d):match("([^/]+)$") or tostring(d)
                                if dn:lower() == tLow then rdeps[#rdeps + 1] = appName; break end
                            end
                        end
                    end
                end
            end
            return rdeps, nil
        end

        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            return ext.run_os_pkg_uninstall(ctx, pkgNames, opts, {
                provider = PROVIDER,
                lock_name = "scoop",
                lowercase_key = true,
                remove_label = "scoop uninstall",
                query = query_installed,
                is_protected = function(_, pkgLow)
                    if PROTECTED_SCOOP[pkgLow] or pkgLow:find("vcredist", 1, true) then
                        return "protected core Scoop/VC++ package"
                    end
                end,
                pre_remove_check = function(pkg, _, _, pfx)
                    local rdeps, rErr = find_scoop_rdeps(pkg, pfx)
                    if not rdeps then return false, rErr .. " (fail-closed conservative KEEP)" end
                    if #rdeps > 0 then return false, "still required by Scoop app(s): " .. table.concat(rdeps, ", ") end
                    return true
                end,
                remove_exec = function(pkg)
                    return scope:exec({ scoop_bin(), "uninstall", pkg }, { check = false, clean_env = true })
                end,
            })
        end

        local api = {
            name = "scoop",
            query = query_installed,
            probe_binding = ext.make_probe_binding("scoop", "scoop", query_installed, {
                format_origin = function(pkg, _, pfx) return pfx or ("scoop:" .. pkg) end,
            }),
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = ext.make_liveness_check(PROVIDER, "scoop app", query_installed, { ignore_ver = "installed" }), priority = 10 } },
            services = {
                os_pkg_mgr = { scoop = { name = "scoop", impl = api, priority = 20 } },
                channel = { scoop = { name = "scoop", impl = api, priority = 20 } },
            },
        }
    end,
}
