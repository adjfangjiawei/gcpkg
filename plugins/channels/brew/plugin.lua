-- Homebrew Channel Plugin (Boundaries #41-#45, #79).
-- Homebrew installs every formula into its own isolated Cellar prefix (`brew --prefix <pkg>`),
-- which we project cleanly into `<ctx.prefix>` without ever leaking `/opt/homebrew/include`!
local util = require("gcpkg.util")
local version = require("gcpkg.version")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/brew-cli")

        local function brew_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.brew then return cli.bin_map.brew end
            if cli and cli.prefix then
                local cand = util.join(cli.prefix, "bin", "brew")
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: brew missing from installed sys-ports/brew-cli")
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

        local function with_host_lock(ctx, fn)
            return ext.with_host_lock(ctx, "brew", fn)
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.brew) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/brew: invalid formula: " .. tostring(pkg)) end

            local snapAt = os.time()
            local installed, rawVer = query_installed(pkg)
            local beforeSet, afterSet
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: Homebrew formula '" .. pkg .. "' not installed; pass --allow-host-install or run: brew install " .. pkg)
                end
                with_host_lock(ctx, function()
                    installed, rawVer = query_installed(pkg)
                    if installed then
                        beforeSet = { [pkg] = true }
                        afterSet = { [pkg] = true }
                        return
                    end
                    beforeSet = snapshot_installed()
                    local rc = scope:exec({ brew_bin(), "install", "--", pkg }, { log = ctx and ctx.log, check = false, clean_env = true })
                    if rc ~= 0 then error("E_PRIVILEGE_REQUIRED: brew install failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'") end
                    installed, rawVer = query_installed(pkg)
                    if not installed then error("channels/brew: formula '" .. pkg .. "' missing after brew install") end
                    afterSet = snapshot_installed()
                end)
            else
                beforeSet = { [pkg] = true }
                afterSet = { [pkg] = true }
            end

            local normVer = tostring(rawVer or ""):gsub("_%d+$", "")
            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and normVer ~= "" and not version.satisfies(normVer, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: brew formula '" .. pkg .. "' version " .. normVer .. " violates " .. tostring(verRange))
            end

            local pfxOut, pCode = scope:capture({ brew_bin(), "--prefix", "--", pkg }, { clean_env = true })
            local cellar = (pCode == 0 and pfxOut) and util.trim(pfxOut) or nil
            if not cellar or not fs.isdir(cellar) then
                error("channels/brew: cannot locate Cellar prefix for '" .. pkg .. "'")
            end
            local owned = {}
            for _, rel in ipairs(fs.walk_files(cellar) or {}) do
                owned[#owned + 1] = util.join(cellar, rel)
            end
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.actual_version = normVer ~= "" and normVer or rawVer
            projected.external_origin = cellar
            projected.channel = { provider = "plugins/channels/brew", package = pkg, raw_version = rawVer }
            projected.system_effects = { "brew:" .. pkg }
            projected.host_provenance = ext.build_host_provenance(
                "plugins/channels/brew",
                { pkg },
                beforeSet,
                afterSet,
                ctx and ctx.prev_host_provenance,
                { snapshot_before_at = snapAt, installed_versions = { [pkg] = rawVer } }
            )
            ext.record_host_refs(ctx, "plugins/channels/brew", { pkg })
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
                            local crossBlocked, crossReason = ext.check_cross_store_refs(ctx, "plugins/channels/brew", pkg)
                            local contOk, contReason = ext.check_entity_continuity(pkg, curRawVer, opts.provenance_by_pkg and opts.provenance_by_pkg[pkg])
                            if crossBlocked then
                                kept[#kept + 1] = { package = pkg, reason = crossReason }
                            elseif not contOk then
                                kept[#kept + 1] = { package = pkg, reason = contReason }
                            else
                                local usesOut, uCode = scope:capture({ brew_bin(), "uses", "--installed", "--", pkg }, { clean_env = true })
                                if uCode ~= 0 or not usesOut then
                                    kept[#kept + 1] = { package = pkg, reason = "brew uses --installed failed (fail-closed conservative KEEP)" }
                                else
                                    local rdeps = {}
                                    for _, l in ipairs(util.lines(usesOut)) do
                                        local t = util.trim(l)
                                        if t ~= "" and t ~= pkg then rdeps[#rdeps + 1] = t end
                                    end
                                    if #rdeps > 0 then
                                        kept[#kept + 1] = { package = pkg, reason = "still required by Homebrew formula(e): " .. table.concat(rdeps, ", ") }
                                    elseif opts.dry_run then
                                        willRemove[#willRemove + 1] = pkg
                                    else
                                        local rc = scope:exec({ brew_bin(), "uninstall", "--", pkg }, { check = false, clean_env = true })
                                        if rc == 0 then
                                            removed[#removed + 1] = pkg
                                            ext.prune_host_ref(ctx, "plugins/channels/brew", pkg)
                                        elseif opts.strict_purge_host then
                                            error("E_PRIVILEGE_REQUIRED: brew uninstall failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'")
                                        else
                                            kept[#kept + 1] = { package = pkg, reason = "brew uninstall failed (exit " .. tostring(rc) .. ")" }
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

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/brew") then return nil end
            local ok, rawVer = query_installed(m.channel.package)
            if not ok then
                return { ok = false, reason = "brew formula '" .. tostring(m.channel.package) .. "' was removed from host" }
            end
            if m.channel.raw_version and rawVer ~= m.channel.raw_version then
                return { ok = false, reason = "brew formula '" .. tostring(m.channel.package) .. "' drifted (" .. tostring(m.channel.raw_version) .. " -> " .. tostring(rawVer) .. ")" }
            end
            return { ok = true }
        end

        local function probe_binding(_, pkgSpec)
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.brew) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then return { installed = false } end
            local ok, rawVer = query_installed(pkg)
            if not ok then return { installed = false } end
            local normVer = tostring(rawVer or ""):gsub("_%d+$", "")
            return {
                installed = true,
                actual_version = normVer ~= "" and normVer or rawVer,
                origin = "brew:" .. pkg .. "=" .. tostring(rawVer),
            }
        end

        local api = {
            name = "brew",
            query = query_installed,
            probe_binding = probe_binding,
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = {
                os_pkg_mgr = { brew = { name = "brew", impl = api, priority = 10 } },
                channel = { brew = { name = "brew", impl = api, priority = 10 } },
            },
        }
    end,
}
