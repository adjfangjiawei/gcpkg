-- openSUSE / SLES Zypper Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")
local version = require("gcpkg.version")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/zypper-cli")

        local function tool(name)
            if cli and type(cli.bin_map) == "table" and cli.bin_map[name] then return cli.bin_map[name] end
            if cli and cli.prefix then
                local cand = util.join(cli.prefix, "bin", name)
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: '" .. name .. "' missing from installed sys-ports/zypper-cli")
        end

        local PROTECTED_RPMS = {
            glibc = true, systemd = true, rpm = true, zypper = true, bash = true,
            filesystem = true, coreutils = true, sudo = true,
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

        local function with_host_lock(ctx, fn)
            return ext.with_host_lock(ctx, "zypper", fn)
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.zypper) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/zypper: invalid package name: " .. tostring(pkg)) end

            local snapAt = os.time()
            local installed, ver = query_installed(pkg)
            local beforeSet, afterSet
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: zypper package '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                with_host_lock(ctx, function()
                    installed, ver = query_installed(pkg)
                    if installed then
                        beforeSet = { [pkg] = true }; afterSet = { [pkg] = true }; return
                    end
                    beforeSet = snapshot_installed()
                    local rc = scope:exec(ext.wrap_sudo(scope, { tool("zypper"), "--non-interactive", "install", "--", pkg }), {
                        log = ctx and ctx.log, check = false, clean_env = true,
                    })
                    if rc ~= 0 then error("E_PRIVILEGE_REQUIRED: zypper install failed (exit " .. tostring(rc) .. ")") end
                    installed, ver = query_installed(pkg)
                    if not installed then error("channels/zypper: package '" .. pkg .. "' missing after zypper install") end
                    afterSet = snapshot_installed()
                end)
            else
                beforeSet = { [pkg] = true }
                afterSet = { [pkg] = true }
            end

            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and ver and ver ~= "" and not version.satisfies(ver, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: zypper package '" .. pkg .. "' version " .. ver .. " violates " .. tostring(verRange))
            end

            local filesOut, fCode = scope:capture({ tool("rpm"), "-ql", "--", pkg }, { clean_env = true })
            if fCode ~= 0 then error("channels/zypper: rpm -ql failed for '" .. pkg .. "'") end
            local projected = ext.project_package_files(ctx, util.lines(filesOut or ""), opts)
            projected.actual_version = ver
            projected.external_origin = "zypper:" .. pkg .. "=" .. tostring(ver)
            projected.channel = { provider = "plugins/channels/zypper", package = pkg, raw_version = ver }
            projected.system_effects = { "zypper:" .. pkg }
            projected.host_provenance = ext.build_host_provenance(
                "plugins/channels/zypper", { pkg }, beforeSet, afterSet,
                ctx and ctx.prev_host_provenance, { snapshot_before_at = snapAt, installed_versions = { [pkg] = ver } }
            )
            ext.record_host_refs(ctx, "plugins/channels/zypper", { pkg })
            return projected
        end

        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            opts = opts or {}
            local willRemove, removed, kept = {}, {}, {}
            with_host_lock(ctx, function()
                for _, rawPkg in ipairs(pkgNames or {}) do
                    local pkg = util.trim(tostring(rawPkg or ""))
                    if pkg ~= "" and pkg:sub(1, 1) ~= "-" then
                        local okInst, curVer = query_installed(pkg)
                        if not okInst then
                            kept[#kept + 1] = { package = pkg, reason = "not installed on host" }
                        elseif PROTECTED_RPMS[pkg] then
                            kept[#kept + 1] = { package = pkg, reason = "protected core openSUSE/SLES system package" }
                        else
                            local crossBlocked, crossReason = ext.check_cross_store_refs(ctx, "plugins/channels/zypper", pkg)
                            local contOk, contReason = ext.check_entity_continuity(pkg, curVer, opts.provenance_by_pkg and opts.provenance_by_pkg[pkg])
                            if crossBlocked then
                                kept[#kept + 1] = { package = pkg, reason = crossReason }
                            elseif not contOk then
                                kept[#kept + 1] = { package = pkg, reason = contReason }
                            else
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
                                if queryFailed then
                                    kept[#kept + 1] = { package = pkg, reason = "rpm reverse-dependency query failed (fail-closed conservative KEEP)" }
                                elseif #rdeps > 0 then
                                    kept[#kept + 1] = { package = pkg, reason = "still required by host RPM(s): " .. table.concat(rdeps, ", ") }
                                else
                                    local _, simCode = scope:capture({ tool("zypper"), "--non-interactive", "remove", "--dry-run", "--no-clean-deps", "--", pkg }, {
                                        env = { LC_ALL = "C" }, clean_env = true,
                                    })
                                    if simCode ~= 0 then
                                        kept[#kept + 1] = { package = pkg, reason = "zypper dry-run refused removal (conservative KEEP)" }
                                    elseif opts.dry_run then
                                        willRemove[#willRemove + 1] = pkg
                                    else
                                        local rc = scope:exec(ext.wrap_sudo(scope, { tool("zypper"), "--non-interactive", "remove", "--no-clean-deps", "--", pkg }), { check = false, clean_env = true })
                                        if rc == 0 then
                                            removed[#removed + 1] = pkg
                                            ext.prune_host_ref(ctx, "plugins/channels/zypper", pkg)
                                        elseif opts.strict_purge_host then
                                            error("E_PRIVILEGE_REQUIRED: zypper remove failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'")
                                        else
                                            kept[#kept + 1] = { package = pkg, reason = "zypper remove failed (exit " .. tostring(rc) .. ")" }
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
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.zypper) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then return { installed = false } end
            local ok, ver = query_installed(pkg)
            if not ok then return { installed = false } end
            return { installed = true, actual_version = ver, origin = "zypper:" .. pkg .. "=" .. tostring(ver) }
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/zypper") then return nil end
            local ok, ver = query_installed(m.channel.package)
            if not ok then return { ok = false, reason = "zypper package '" .. tostring(m.channel.package) .. "' removed" } end
            if m.channel.raw_version and ver ~= m.channel.raw_version then
                return { ok = false, reason = "zypper package '" .. tostring(m.channel.package) .. "' version drifted" }
            end
            return { ok = true }
        end

        local api = {
            name = "zypper",
            query = query_installed,
            probe_binding = probe_binding,
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = {
                os_pkg_mgr = { zypper = { name = "zypper", impl = api, priority = 40 } },
                channel = { zypper = { name = "zypper", impl = api, priority = 40 } },
            },
        }
    end,
}
