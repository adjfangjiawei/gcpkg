-- macOS MacPorts Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")
local version = require("gcpkg.version")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/macports-cli")

        local function port_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.port then return cli.bin_map.port end
            if cli and cli.prefix then
                local cand = util.join(cli.prefix, "bin", "port")
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: port missing from installed sys-ports/macports-cli")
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

        local function with_host_lock(ctx, fn)
            return ext.with_host_lock(ctx, "macports", fn)
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.macports) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/macports: invalid port name: " .. tostring(pkg)) end

            local snapAt = os.time()
            local installed, rawVer = query_installed(pkg)
            local beforeSet, afterSet
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: MacPorts port '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                with_host_lock(ctx, function()
                    installed, rawVer = query_installed(pkg)
                    if installed then
                        beforeSet = { [pkg] = true }; afterSet = { [pkg] = true }; return
                    end
                    beforeSet = snapshot_installed()
                    local rc = scope:exec(ext.wrap_sudo(scope, { port_bin(), "install", pkg }), { log = ctx and ctx.log, check = false, clean_env = true })
                    if rc ~= 0 then error("E_PRIVILEGE_REQUIRED: port install failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'") end
                    installed, rawVer = query_installed(pkg)
                    if not installed then error("channels/macports: port '" .. pkg .. "' missing after port install") end
                    afterSet = snapshot_installed()
                end)
            else
                beforeSet = { [pkg] = true }
                afterSet = { [pkg] = true }
            end

            local normVer = tostring(rawVer or ""):gsub("_%d+$", "")
            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and normVer ~= "" and not version.satisfies(normVer, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: MacPorts port '" .. pkg .. "' version " .. normVer .. " violates " .. tostring(verRange))
            end

            local filesOut, fCode = scope:capture({ port_bin(), "contents", pkg }, { clean_env = true })
            if fCode ~= 0 then error("channels/macports: port contents failed for '" .. pkg .. "'") end
            local owned = {}
            for _, line in ipairs(util.lines(filesOut or "")) do
                local t = util.trim(line)
                if t:sub(1, 1) == "/" then owned[#owned + 1] = t end
            end
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.actual_version = normVer ~= "" and normVer or rawVer
            projected.external_origin = "macports:" .. pkg .. "=" .. tostring(rawVer)
            projected.channel = { provider = "plugins/channels/macports", package = pkg, raw_version = rawVer }
            projected.system_effects = { "macports:" .. pkg }
            projected.host_provenance = ext.build_host_provenance(
                "plugins/channels/macports", { pkg }, beforeSet, afterSet,
                ctx and ctx.prev_host_provenance, { snapshot_before_at = snapAt, installed_versions = { [pkg] = rawVer } }
            )
            ext.record_host_refs(ctx, "plugins/channels/macports", { pkg })
            return projected
        end

        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            opts = opts or {}
            local willRemove, removed, kept = {}, {}, {}
            with_host_lock(ctx, function()
                for _, rawPkg in ipairs(pkgNames or {}) do
                    local pkg = util.trim(tostring(rawPkg or ""))
                    if pkg ~= "" and pkg:sub(1, 1) ~= "-" then
                        local okInst, curRawVer = query_installed(pkg)
                        if not okInst then
                            kept[#kept + 1] = { package = pkg, reason = "not installed on host" }
                        else
                            local crossBlocked, crossReason = ext.check_cross_store_refs(ctx, "plugins/channels/macports", pkg)
                            local contOk, contReason = ext.check_entity_continuity(pkg, curRawVer, opts.provenance_by_pkg and opts.provenance_by_pkg[pkg])
                            if crossBlocked then
                                kept[#kept + 1] = { package = pkg, reason = crossReason }
                            elseif not contOk then
                                kept[#kept + 1] = { package = pkg, reason = contReason }
                            else
                                local rOut, rCode = scope:capture({ port_bin(), "-q", "dependents", pkg }, { clean_env = true })
                                if rCode ~= 0 or not rOut then
                                    kept[#kept + 1] = { package = pkg, reason = "port dependents query failed (fail-closed conservative KEEP)" }
                                else
                                    local rdeps = {}
                                    for _, l in ipairs(util.lines(rOut)) do
                                        local t = util.trim(l)
                                        if t ~= "" and not t:find("has no dependents", 1, true) and t ~= pkg then
                                            rdeps[#rdeps + 1] = t
                                        end
                                    end
                                    if #rdeps > 0 then
                                        kept[#kept + 1] = { package = pkg, reason = "still required by MacPorts port(s): " .. table.concat(rdeps, ", ") }
                                    else
                                        local _, simCode = scope:capture({ port_bin(), "-y", "uninstall", pkg }, { clean_env = true })
                                        if simCode ~= 0 then
                                            kept[#kept + 1] = { package = pkg, reason = "port -y uninstall dry-run refused removal (conservative KEEP)" }
                                        elseif opts.dry_run then
                                            willRemove[#willRemove + 1] = pkg
                                        else
                                            local rc = scope:exec(ext.wrap_sudo(scope, { port_bin(), "uninstall", pkg }), { check = false, clean_env = true })
                                            if rc == 0 then
                                                removed[#removed + 1] = pkg
                                                ext.prune_host_ref(ctx, "plugins/channels/macports", pkg)
                                            elseif opts.strict_purge_host then
                                                error("E_PRIVILEGE_REQUIRED: port uninstall failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'")
                                            else
                                                kept[#kept + 1] = { package = pkg, reason = "port uninstall failed (exit " .. tostring(rc) .. ")" }
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end)
            return { will_remove = willRemove, removed = removed, kept = kept }
        end

        local function probe_binding(_, pkgSpec)
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.macports) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then return { installed = false } end
            local ok, rawVer = query_installed(pkg)
            if not ok then return { installed = false } end
            local normVer = tostring(rawVer or ""):gsub("_%d+$", "")
            return {
                installed = true,
                actual_version = normVer ~= "" and normVer or rawVer,
                origin = "macports:" .. pkg .. "=" .. tostring(rawVer),
            }
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/macports") then return nil end
            local ok, rawVer = query_installed(m.channel.package)
            if not ok then return { ok = false, reason = "MacPorts port '" .. tostring(m.channel.package) .. "' removed" } end
            if m.channel.raw_version and rawVer ~= m.channel.raw_version then
                return { ok = false, reason = "MacPorts port '" .. tostring(m.channel.package) .. "' drifted" }
            end
            return { ok = true }
        end

        local api = {
            name = "macports",
            query = query_installed,
            probe_binding = probe_binding,
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = {
                os_pkg_mgr = { macports = { name = "macports", impl = api, priority = 20 } },
                channel = { macports = { name = "macports", impl = api, priority = 20 } },
            },
        }
    end,
}
