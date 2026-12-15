-- FreeBSD `pkg` Channel Plugin (Boundaries #41-#45, #64, #79).
local util = require("gcpkg.util")
local version = require("gcpkg.version")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/pkg-cli")

        local function pkg_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.pkg then return cli.bin_map.pkg end
            if cli and cli.prefix then
                local cand = util.join(cli.prefix, "bin", "pkg")
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: pkg missing from installed sys-ports/pkg-cli")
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

        local function with_host_lock(ctx, fn)
            return ext.with_host_lock(ctx, "pkg", fn)
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.pkg) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/pkg: invalid package: " .. tostring(pkg)) end

            local snapAt = os.time()
            local installed, rawVer = query_installed(pkg)
            local beforeSet, afterSet
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: FreeBSD pkg '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                with_host_lock(ctx, function()
                    installed, rawVer = query_installed(pkg)
                    if installed then
                        beforeSet = { [pkg] = true }; afterSet = { [pkg] = true }; return
                    end
                    beforeSet = snapshot_installed()
                    local rc = scope:exec(ext.wrap_sudo(scope, { pkg_bin(), "install", "-y", "--", pkg }), { log = ctx and ctx.log, check = false, clean_env = true })
                    if rc ~= 0 then error("E_PRIVILEGE_REQUIRED: pkg install failed (exit " .. tostring(rc) .. ")") end
                    installed, rawVer = query_installed(pkg)
                    if not installed then error("channels/pkg: package '" .. pkg .. "' missing after pkg install") end
                    afterSet = snapshot_installed()
                end)
            else
                beforeSet = { [pkg] = true }
                afterSet = { [pkg] = true }
            end

            local normVer = tostring(rawVer or ""):gsub("_%d+$", ""):gsub(",%d+$", "")
            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and normVer ~= "" and not version.satisfies(normVer, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: FreeBSD pkg '" .. pkg .. "' version " .. normVer .. " violates " .. tostring(verRange))
            end

            local filesOut, fCode = scope:capture({ pkg_bin(), "info", "-l", "--", pkg }, { clean_env = true })
            if fCode ~= 0 then error("channels/pkg: pkg info -l failed for '" .. pkg .. "'") end
            local owned = {}
            for _, line in ipairs(util.lines(filesOut or "")) do
                local t = util.trim(line)
                if t:sub(1, 1) == "/" then owned[#owned + 1] = t end
            end
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.actual_version = normVer ~= "" and normVer or rawVer
            projected.external_origin = "pkg:" .. pkg .. "=" .. tostring(rawVer)
            projected.channel = { provider = "plugins/channels/pkg", package = pkg, raw_version = rawVer }
            projected.system_effects = { "pkg:" .. pkg }
            projected.host_provenance = ext.build_host_provenance(
                "plugins/channels/pkg", { pkg }, beforeSet, afterSet,
                ctx and ctx.prev_host_provenance, { snapshot_before_at = snapAt, installed_versions = { [pkg] = rawVer } }
            )
            ext.record_host_refs(ctx, "plugins/channels/pkg", { pkg })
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
                            local crossBlocked, crossReason = ext.check_cross_store_refs(ctx, "plugins/channels/pkg", pkg)
                            local contOk, contReason = ext.check_entity_continuity(pkg, curRawVer, opts.provenance_by_pkg and opts.provenance_by_pkg[pkg])
                            if crossBlocked then
                                kept[#kept + 1] = { package = pkg, reason = crossReason }
                            elseif not contOk then
                                kept[#kept + 1] = { package = pkg, reason = contReason }
                            else
                                local vkOut, vkCode = scope:capture({ pkg_bin(), "query", "%V\t%k", "--", pkg }, { clean_env = true })
                                local vital, locked = (vkCode == 0 and vkOut) and vkOut:match("^([^\t]*)\t([^\r\n]*)") or nil, nil
                                if vkCode ~= 0 then
                                    kept[#kept + 1] = { package = pkg, reason = "pkg query vital/locked failed (fail-closed conservative KEEP)" }
                                elseif util.trim(vital or "") == "1" or util.trim(locked or "") == "1" then
                                    kept[#kept + 1] = { package = pkg, reason = "vital/locked FreeBSD system package" }
                                else
                                    local rOut, rCode = scope:capture({ pkg_bin(), "query", "%rn", "--", pkg }, { clean_env = true })
                                    if rCode ~= 0 or not rOut then
                                        kept[#kept + 1] = { package = pkg, reason = "pkg query %rn failed (fail-closed conservative KEEP)" }
                                    else
                                        local rdeps = {}
                                        for _, l in ipairs(util.lines(rOut)) do
                                            local t = util.trim(l)
                                            if t ~= "" and t ~= pkg then rdeps[#rdeps + 1] = t end
                                        end
                                        if #rdeps > 0 then
                                            kept[#kept + 1] = { package = pkg, reason = "still required by FreeBSD pkg(s): " .. table.concat(rdeps, ", ") }
                                        else
                                            local _, simCode = scope:capture({ pkg_bin(), "delete", "-n", "--", pkg }, { clean_env = true })
                                            if simCode ~= 0 then
                                                kept[#kept + 1] = { package = pkg, reason = "pkg delete -n dry-run refused removal (conservative KEEP)" }
                                            elseif opts.dry_run then
                                                willRemove[#willRemove + 1] = pkg
                                            else
                                                local rc = scope:exec(ext.wrap_sudo(scope, { pkg_bin(), "delete", "-y", "--", pkg }), { check = false, clean_env = true })
                                                if rc == 0 then
                                                    removed[#removed + 1] = pkg
                                                    ext.prune_host_ref(ctx, "plugins/channels/pkg", pkg)
                                                elseif opts.strict_purge_host then
                                                    error("E_PRIVILEGE_REQUIRED: pkg delete failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'")
                                                else
                                                    kept[#kept + 1] = { package = pkg, reason = "pkg delete failed (exit " .. tostring(rc) .. ")" }
                                                end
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
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.pkg) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then return { installed = false } end
            local ok, rawVer = query_installed(pkg)
            if not ok then return { installed = false } end
            local normVer = tostring(rawVer or ""):gsub("_%d+$", ""):gsub(",%d+$", "")
            return {
                installed = true,
                actual_version = normVer ~= "" and normVer or rawVer,
                origin = "pkg:" .. pkg .. "=" .. tostring(rawVer),
            }
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/pkg") then return nil end
            local ok, rawVer = query_installed(m.channel.package)
            if not ok then return { ok = false, reason = "FreeBSD pkg '" .. tostring(m.channel.package) .. "' removed" } end
            if m.channel.raw_version and rawVer ~= m.channel.raw_version then
                return { ok = false, reason = "FreeBSD pkg '" .. tostring(m.channel.package) .. "' drifted" }
            end
            return { ok = true }
        end

        local api = {
            name = "pkg",
            query = query_installed,
            probe_binding = probe_binding,
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = {
                os_pkg_mgr = { pkg = { name = "pkg", impl = api, priority = 10 } },
                channel = { pkg = { name = "pkg", impl = api, priority = 10 } },
            },
        }
    end,
}
