-- Windows Chocolatey Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")
local version = require("gcpkg.version")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/choco-cli")

        local function choco_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.choco then return cli.bin_map.choco end
            if cli and cli.prefix then
                for _, n in ipairs({ "choco.exe", "choco.cmd", "choco" }) do
                    local cand = util.join(cli.prefix, "bin", n)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: choco missing from installed sys-ports/choco-cli")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ choco_bin(), "list", "--local-only", "--exact", "--limit-output", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local name, ver = util.trim(out):match("^([^|]+)|(.+)$")
            return (name ~= nil and name:lower() == pkg:lower()), ver
        end

        local function snapshot_installed()
            local out, code = scope:capture({ choco_bin(), "list", "--local-only", "--limit-output" }, { clean_env = true })
            if code ~= 0 or not out then
                error("E_CHANNEL_SNAPSHOT_FAILED: choco list --local-only failed (exit " .. tostring(code) .. ")")
            end
            local set = {}
            for _, line in ipairs(util.lines(out)) do
                local name = util.trim(line):match("^([^|]+)|")
                if name and name ~= "" then set[name:lower()] = true end
            end
            return set
        end

        local function with_host_lock(ctx, fn)
            return ext.with_host_lock(ctx, "choco", fn)
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.choco) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/choco: invalid package name: " .. tostring(pkg)) end

            local snapAt = os.time()
            local installed, ver = query_installed(pkg)
            local beforeSet, afterSet
            local pkgLow = pkg:lower()
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: choco package '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                with_host_lock(ctx, function()
                    installed, ver = query_installed(pkg)
                    if installed then
                        beforeSet = { [pkgLow] = true }; afterSet = { [pkgLow] = true }; return
                    end
                    beforeSet = snapshot_installed()
                    local rc = scope:exec({ choco_bin(), "install", "-y", pkg }, { log = ctx and ctx.log, check = false, clean_env = true })
                    if rc ~= 0 then error("E_PRIVILEGE_REQUIRED: choco install failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'") end
                    installed, ver = query_installed(pkg)
                    if not installed then error("channels/choco: package '" .. pkg .. "' missing after choco install") end
                    afterSet = snapshot_installed()
                end)
            else
                beforeSet = { [pkgLow] = true }
                afterSet = { [pkgLow] = true }
            end

            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and ver and ver ~= "" and not version.satisfies(ver, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: choco package '" .. pkg .. "' version " .. ver .. " violates " .. tostring(verRange))
            end

            local prov = ext.build_host_provenance(
                "plugins/channels/choco", { pkgLow }, beforeSet, afterSet,
                ctx and ctx.prev_host_provenance, { snapshot_before_at = snapAt, installed_versions = { [pkgLow] = ver } }
            )
            ext.record_host_refs(ctx, "plugins/channels/choco", { pkgLow })
            return {
                scope = "system",
                portable = false,
                actual_version = ver,
                external_origin = "choco:" .. pkg .. "=" .. tostring(ver),
                channel = { provider = "plugins/channels/choco", package = pkg, raw_version = ver },
                system_effects = { "choco:" .. pkg },
                host_provenance = prov,
                includes = {}, libdirs = {}, binaries = {}, libs = {},
            }
        end

        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            opts = opts or {}
            local willRemove, removed, kept = {}, {}, {}
            with_host_lock(ctx, function()
                for _, rawPkg in ipairs(pkgNames or {}) do
                    local pkg = util.trim(tostring(rawPkg or ""))
                    if pkg ~= "" and pkg:sub(1, 1) ~= "-" then
                        local pkgLow = pkg:lower()
                        local okInst, curVer = query_installed(pkg)
                        if not okInst then
                            kept[#kept + 1] = { package = pkg, reason = "not installed on host" }
                        elseif pkgLow == "chocolatey" or pkgLow:find("vcredist", 1, true) or pkgLow:find("dotnet", 1, true) then
                            kept[#kept + 1] = { package = pkg, reason = "protected Windows/Chocolatey runtime package" }
                        else
                            local crossBlocked, crossReason = ext.check_cross_store_refs(ctx, "plugins/channels/choco", pkgLow)
                            local contOk, contReason = ext.check_entity_continuity(pkgLow, curVer, opts.provenance_by_pkg and (opts.provenance_by_pkg[pkg] or opts.provenance_by_pkg[pkgLow]))
                            if crossBlocked then
                                kept[#kept + 1] = { package = pkg, reason = crossReason }
                            elseif not contOk then
                                kept[#kept + 1] = { package = pkg, reason = contReason }
                            else
                                local _, simCode = scope:capture({ choco_bin(), "uninstall", "--whatif", "-y", pkg }, { clean_env = true })
                                if simCode ~= 0 then
                                    kept[#kept + 1] = { package = pkg, reason = "choco uninstall --whatif refused removal (fail-closed conservative KEEP)" }
                                elseif opts.dry_run then
                                    willRemove[#willRemove + 1] = pkg
                                else
                                    local rc = scope:exec({ choco_bin(), "uninstall", "-y", pkg }, { check = false, clean_env = true })
                                    if rc == 0 then
                                        removed[#removed + 1] = pkg
                                        ext.prune_host_ref(ctx, "plugins/channels/choco", pkgLow)
                                    elseif opts.strict_purge_host then
                                        error("E_PRIVILEGE_REQUIRED: choco uninstall failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'")
                                    else
                                        kept[#kept + 1] = { package = pkg, reason = "choco uninstall failed (exit " .. tostring(rc) .. ")" }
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
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.choco) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then return { installed = false } end
            local ok, ver = query_installed(pkg)
            if not ok then return { installed = false } end
            return { installed = true, actual_version = ver, origin = "choco:" .. pkg .. "=" .. tostring(ver) }
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/choco") then return nil end
            local ok, ver = query_installed(m.channel.package)
            if not ok then return { ok = false, reason = "choco package '" .. tostring(m.channel.package) .. "' removed" } end
            if m.channel.raw_version and ver ~= m.channel.raw_version then
                return { ok = false, reason = "choco package '" .. tostring(m.channel.package) .. "' drifted" }
            end
            return { ok = true }
        end

        local api = {
            name = "choco",
            query = query_installed,
            probe_binding = probe_binding,
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = {
                os_pkg_mgr = { choco = { name = "choco", impl = api, priority = 30 } },
                channel = { choco = { name = "choco", impl = api, priority = 30 } },
            },
        }
    end,
}
