-- Alpine Linux APK Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")
local version = require("gcpkg.version")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/apk-cli")

        local function apk_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.apk then return cli.bin_map.apk end
            if cli and cli.prefix then
                local cand = util.join(cli.prefix, "bin", "apk")
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: apk missing from installed sys-ports/apk-cli")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ apk_bin(), "info", "-v", "--", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local line = util.trim(util.lines(out)[1] or "")
            if line == "" then return false, nil end
            local pfx = pkg .. "-"
            local rawVer = util.startswith(line, pfx) and line:sub(#pfx + 1) or line
            return true, rawVer
        end

        local function normalize_apk_ver(rawVer)
            return tostring(rawVer or ""):gsub("%-r%d+$", "")
        end

        local PROTECTED_APKS = {
            musl = true, busybox = true, ["alpine-baselayout"] = true, ["apk-tools"] = true,
        }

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

        local function with_host_lock(ctx, fn)
            return ext.with_host_lock(ctx, "apk", fn)
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.apk) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/apk: invalid package name: " .. tostring(pkg)) end

            local snapAt = os.time()
            local installed, rawVer = query_installed(pkg)
            local beforeSet, afterSet
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: apk package '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                with_host_lock(ctx, function()
                    installed, rawVer = query_installed(pkg)
                    if installed then
                        beforeSet = { [pkg] = true }; afterSet = { [pkg] = true }; return
                    end
                    beforeSet = snapshot_installed()
                    local rc = scope:exec(ext.wrap_sudo(scope, { apk_bin(), "add", "--no-cache", "--", pkg }), {
                        log = ctx and ctx.log, check = false, clean_env = true,
                    })
                    if rc ~= 0 then error("E_PRIVILEGE_REQUIRED: apk add failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'") end
                    installed, rawVer = query_installed(pkg)
                    if not installed then error("channels/apk: package '" .. pkg .. "' missing after apk add") end
                    afterSet = snapshot_installed()
                end)
            else
                beforeSet = { [pkg] = true }
                afterSet = { [pkg] = true }
            end

            local normVer = normalize_apk_ver(rawVer)
            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and normVer ~= "" and not version.satisfies(normVer, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: apk package '" .. pkg .. "' version " .. normVer .. " violates " .. tostring(verRange))
            end

            local filesOut, fCode = scope:capture({ apk_bin(), "info", "-L", "--", pkg }, { clean_env = true })
            if fCode ~= 0 then error("channels/apk: apk info -L failed for '" .. pkg .. "'") end
            local absFiles = {}
            for _, line in ipairs(util.lines(filesOut or "")) do
                local trimmed = util.trim(line)
                if trimmed ~= "" and not trimmed:match("contains:$") then
                    absFiles[#absFiles + 1] = trimmed:sub(1, 1) == "/" and trimmed or ("/" .. trimmed)
                end
            end
            local projected = ext.project_package_files(ctx, absFiles, opts)
            projected.actual_version = normVer ~= "" and normVer or rawVer
            projected.external_origin = "apk:" .. pkg .. "=" .. tostring(rawVer)
            projected.channel = { provider = "plugins/channels/apk", package = pkg, raw_version = rawVer }
            projected.system_effects = { "apk:" .. pkg }
            projected.host_provenance = ext.build_host_provenance(
                "plugins/channels/apk", { pkg }, beforeSet, afterSet,
                ctx and ctx.prev_host_provenance, { snapshot_before_at = snapAt, installed_versions = { [pkg] = rawVer } }
            )
            ext.record_host_refs(ctx, "plugins/channels/apk", { pkg })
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
                        elseif PROTECTED_APKS[pkg] then
                            kept[#kept + 1] = { package = pkg, reason = "protected core Alpine system package" }
                        else
                            local crossBlocked, crossReason = ext.check_cross_store_refs(ctx, "plugins/channels/apk", pkg)
                            local contOk, contReason = ext.check_entity_continuity(pkg, curRawVer, opts.provenance_by_pkg and opts.provenance_by_pkg[pkg])
                            if crossBlocked then
                                kept[#kept + 1] = { package = pkg, reason = crossReason }
                            elseif not contOk then
                                kept[#kept + 1] = { package = pkg, reason = contReason }
                            else
                                local rOut, rCode = scope:capture({ apk_bin(), "info", "-r", "--", pkg }, { clean_env = true })
                                if rCode ~= 0 or not rOut then
                                    kept[#kept + 1] = { package = pkg, reason = "apk info -r failed (fail-closed conservative KEEP)" }
                                else
                                    local rdeps = {}
                                    for _, line in ipairs(util.lines(rOut)) do
                                        local t = util.trim(line)
                                        if t ~= "" and not t:match("is required by:$") and t ~= pkg then
                                            rdeps[#rdeps + 1] = t
                                        end
                                    end
                                    if #rdeps > 0 then
                                        kept[#kept + 1] = { package = pkg, reason = "still required by Alpine package(s): " .. table.concat(rdeps, ", ") }
                                    else
                                        local _, simCode = scope:capture({ apk_bin(), "del", "--simulate", "--no-network", "--", pkg }, { clean_env = true })
                                        if simCode ~= 0 then
                                            kept[#kept + 1] = { package = pkg, reason = "apk del --simulate refused removal (conservative KEEP)" }
                                        elseif opts.dry_run then
                                            willRemove[#willRemove + 1] = pkg
                                        else
                                            local rc = scope:exec(ext.wrap_sudo(scope, { apk_bin(), "del", "--no-network", "--", pkg }), { check = false, clean_env = true })
                                            if rc == 0 then
                                                removed[#removed + 1] = pkg
                                                ext.prune_host_ref(ctx, "plugins/channels/apk", pkg)
                                            elseif opts.strict_purge_host then
                                                error("E_PRIVILEGE_REQUIRED: apk del failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'")
                                            else
                                                kept[#kept + 1] = { package = pkg, reason = "apk del failed (exit " .. tostring(rc) .. ")" }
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
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.apk) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then return { installed = false } end
            local ok, rawVer = query_installed(pkg)
            if not ok then return { installed = false } end
            local normVer = normalize_apk_ver(rawVer)
            return {
                installed = true,
                actual_version = normVer ~= "" and normVer or rawVer,
                origin = "apk:" .. pkg .. "=" .. tostring(rawVer),
            }
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/apk") then return nil end
            local ok, rawVer = query_installed(m.channel.package)
            if not ok then return { ok = false, reason = "apk package '" .. tostring(m.channel.package) .. "' removed" } end
            if m.channel.raw_version and rawVer ~= m.channel.raw_version then
                return { ok = false, reason = "apk package '" .. tostring(m.channel.package) .. "' drifted" }
            end
            return { ok = true }
        end

        local api = {
            name = "apk",
            query = query_installed,
            probe_binding = probe_binding,
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = {
                os_pkg_mgr = { apk = { name = "apk", impl = api, priority = 15 } },
                channel = { apk = { name = "apk", impl = api, priority = 15 } },
            },
        }
    end,
}
