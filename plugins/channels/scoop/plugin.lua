-- Windows Scoop Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")
local json = require("gcpkg.json")
local version = require("gcpkg.version")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/scoop-cli")

        local function scoop_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.scoop then return cli.bin_map.scoop end
            if cli and cli.prefix then
                for _, n in ipairs({ "scoop.cmd", "scoop" }) do
                    local cand = util.join(cli.prefix, "bin", n)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: scoop missing from installed sys-ports/scoop-cli")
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

        local function snapshot_installed()
            local out, code = scope:capture({ scoop_bin(), "export" }, { clean_env = true })
            local set = {}
            if code == 0 and out then
                local ok, doc = pcall(json.decode, out)
                if ok and type(doc) == "table" and type(doc.apps) == "table" then
                    for _, app in ipairs(doc.apps) do
                        if type(app) == "table" and type(app.Name) == "string" and app.Name ~= "" then
                            set[app.Name:lower()] = true
                        end
                    end
                end
            end
            return set
        end

        local function with_host_lock(ctx, fn)
            local lockBase = ctx and ctx.cache_dir
            if lockBase and lockBase ~= "" and type(fs.with_lock) == "function" then
                return fs.with_lock(util.join(lockBase, ".locks", "host-channel-scoop.lock"), fn, { exclusive = true, blocking = true })
            end
            return fn()
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.scoop) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/scoop: invalid package name: " .. tostring(pkg)) end

            local snapAt = os.time()
            local installed, ver, pfx = query_installed(pkg)
            local beforeSet, afterSet
            local pkgLow = pkg:lower()
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: scoop app '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                with_host_lock(ctx, function()
                    installed, ver, pfx = query_installed(pkg)
                    if installed then
                        beforeSet = { [pkgLow] = true }; afterSet = { [pkgLow] = true }; return
                    end
                    beforeSet = snapshot_installed()
                    local rc = scope:exec({ scoop_bin(), "install", pkg }, { log = ctx and ctx.log, check = false, clean_env = true })
                    if rc ~= 0 then error("channels/scoop: scoop install failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'") end
                    installed, ver, pfx = query_installed(pkg)
                    if not installed then error("channels/scoop: app '" .. pkg .. "' missing after scoop install") end
                    afterSet = snapshot_installed()
                end)
            else
                beforeSet = { [pkgLow] = true }
                afterSet = { [pkgLow] = true }
            end

            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and ver and ver ~= "installed" and not version.satisfies(ver, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: scoop app '" .. pkg .. "' version " .. ver .. " violates " .. tostring(verRange))
            end

            local owned = {}
            if pfx and fs.isdir(pfx) then
                for _, rel in ipairs(fs.walk_files(pfx) or {}) do owned[#owned + 1] = util.join(pfx, rel) end
            end
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.actual_version = ver
            projected.external_origin = pfx or ("scoop:" .. pkg)
            projected.channel = { provider = "plugins/channels/scoop", package = pkg, raw_version = ver, prefix = pfx }
            projected.system_effects = { "scoop:" .. pkg }
            projected.host_provenance = ext.build_host_provenance(
                "plugins/channels/scoop", { pkgLow }, beforeSet, afterSet,
                ctx and ctx.prev_host_provenance, { snapshot_before_at = snapAt }
            )
            return projected
        end

        local function uninstall_host_pkgs(_, pkgNames, opts)
            opts = opts or {}
            local willRemove, removed, kept = {}, {}, {}
            for _, rawPkg in ipairs(pkgNames or {}) do
                local pkg = util.trim(tostring(rawPkg or ""))
                if pkg ~= "" and pkg:sub(1, 1) ~= "-" then
                    if not query_installed(pkg) then
                        kept[#kept + 1] = { package = pkg, reason = "not installed on host" }
                    elseif opts.dry_run then
                        willRemove[#willRemove + 1] = pkg
                    else
                        local rc = scope:exec({ scoop_bin(), "uninstall", pkg }, { check = false, clean_env = true })
                        if rc == 0 then removed[#removed + 1] = pkg
                        else kept[#kept + 1] = { package = pkg, reason = "scoop uninstall failed (exit " .. tostring(rc) .. ")" } end
                    end
                end
            end
            return { will_remove = willRemove, removed = removed, kept = kept }
        end

        local function probe_binding(_, pkgSpec)
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.scoop) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then return { installed = false } end
            local ok, ver, pfx = query_installed(pkg)
            if not ok then return { installed = false } end
            return { installed = true, actual_version = ver, origin = pfx or ("scoop:" .. pkg) }
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/scoop") then return nil end
            local ok, ver = query_installed(m.channel.package)
            if not ok then return { ok = false, reason = "scoop app '" .. tostring(m.channel.package) .. "' removed" } end
            if m.channel.raw_version and m.channel.raw_version ~= "installed" and ver ~= m.channel.raw_version then
                return { ok = false, reason = "scoop app '" .. tostring(m.channel.package) .. "' drifted" }
            end
            return { ok = true }
        end

        local api = {
            name = "scoop",
            query = query_installed,
            probe_binding = probe_binding,
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = {
                os_pkg_mgr = { scoop = { name = "scoop", impl = api, priority = 20 } },
                channel = { scoop = { name = "scoop", impl = api, priority = 20 } },
            },
        }
    end,
}
