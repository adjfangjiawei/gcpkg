-- Windows Package Manager (winget) Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")
local version = require("gcpkg.version")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/winget-cli")

        local function winget_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.winget then return cli.bin_map.winget end
            if cli and cli.prefix then
                for _, n in ipairs({ "winget.exe", "winget.cmd", "winget" }) do
                    local cand = util.join(cli.prefix, "bin", n)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: winget missing from installed sys-ports/winget-cli")
        end

        local function query_installed(pkgId)
            local out, code = scope:capture({ winget_bin(), "list", "--id", pkgId, "--exact" }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            if out:find(pkgId, 1, true) then
                local esc = pkgId:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
                local ver = out:match(esc .. "%s+([%d%.%w%-]+)")
                return true, ver or "installed"
            end
            return false, nil
        end

        local function with_host_lock(ctx, fn)
            return ext.with_host_lock(ctx, "winget", fn)
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkgId = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.winget) or tostring(pkgSpec or "")
            if pkgId == "" or pkgId:sub(1, 1) == "-" then error("channels/winget: invalid package ID: " .. tostring(pkgId)) end

            local snapAt = os.time()
            local installed, ver = query_installed(pkgId)
            local beforeSet, afterSet
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: winget package '" .. pkgId .. "' not installed; pass --allow-host-install")
                end
                with_host_lock(ctx, function()
                    installed, ver = query_installed(pkgId)
                    if installed then
                        beforeSet = { [pkgId] = true }; afterSet = { [pkgId] = true }; return
                    end
                    beforeSet = {}
                    local rc = scope:exec({
                        winget_bin(), "install", "--id", pkgId, "--exact", "--silent",
                        "--accept-package-agreements", "--accept-source-agreements",
                    }, { log = ctx and ctx.log, check = false, clean_env = true })
                    if rc ~= 0 then error("E_PRIVILEGE_REQUIRED: winget install failed (exit " .. tostring(rc) .. ") for '" .. pkgId .. "'") end
                    installed, ver = query_installed(pkgId)
                    if not installed then error("channels/winget: package '" .. pkgId .. "' missing after winget install") end
                    afterSet = { [pkgId] = true }
                end)
            else
                beforeSet = { [pkgId] = true }
                afterSet = { [pkgId] = true }
            end

            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and ver and ver ~= "installed" and not version.satisfies(ver, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: winget package '" .. pkgId .. "' version " .. ver .. " violates " .. tostring(verRange))
            end

            local prov = ext.build_host_provenance(
                "plugins/channels/winget", { pkgId }, beforeSet, afterSet,
                ctx and ctx.prev_host_provenance, { snapshot_before_at = snapAt, installed_versions = { [pkgId] = ver } }
            )
            ext.record_host_refs(ctx, "plugins/channels/winget", { pkgId })
            return {
                scope = "system",
                portable = false,
                actual_version = ver,
                external_origin = "winget:" .. pkgId .. "=" .. tostring(ver),
                channel = { provider = "plugins/channels/winget", package = pkgId, raw_version = ver },
                system_effects = { "winget:" .. pkgId },
                host_provenance = prov,
                includes = {}, libdirs = {}, binaries = {}, libs = {},
            }
        end

        -- Boundary #79 fail-closed iron law: winget lacks a reverse-dependency graph and a
        -- bounded dry-run removal set (`actual_to_remove ⊆ approved_candidates`), so we MUST
        -- conservatively KEEP host packages instead of blindly running destructive MSI/EXE uninstallers!
        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            opts = opts or {}
            local willRemove, removed, kept = {}, {}, {}
            with_host_lock(ctx, function()
                for _, rawPkg in ipairs(pkgNames or {}) do
                    local pkgId = util.trim(tostring(rawPkg or ""))
                    if pkgId ~= "" and pkgId:sub(1, 1) ~= "-" then
                        local okInst, curVer = query_installed(pkgId)
                        if not okInst then
                            kept[#kept + 1] = { package = pkgId, reason = "not installed on host" }
                        else
                            local low = pkgId:lower()
                            local crossBlocked, crossReason = ext.check_cross_store_refs(ctx, "plugins/channels/winget", pkgId)
                            local contOk, contReason = ext.check_entity_continuity(pkgId, curVer, opts.provenance_by_pkg and opts.provenance_by_pkg[pkgId])
                            if crossBlocked then
                                kept[#kept + 1] = { package = pkgId, reason = crossReason }
                            elseif not contOk then
                                kept[#kept + 1] = { package = pkgId, reason = contReason }
                            elseif low:find("vcredist", 1, true) or low:find("microsoft.windows", 1, true) or low:find("microsoft.vclibs", 1, true) then
                                kept[#kept + 1] = { package = pkgId, reason = "protected Windows system/VC++ runtime package" }
                            else
                                kept[#kept + 1] = {
                                    package = pkgId,
                                    reason = "winget lacks reverse-dependency & dry-run bounded removal proof (Boundary #79 fail-closed conservative KEEP)",
                                }
                            end
                        end
                    end
                end
            end)
            return { will_remove = willRemove, removed = removed, kept = kept }
        end

        local function probe_binding(_, pkgSpec)
            local pkgId = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.winget) or tostring(pkgSpec or "")
            if pkgId == "" or pkgId:sub(1, 1) == "-" then return { installed = false } end
            local ok, ver = query_installed(pkgId)
            if not ok then return { installed = false } end
            return { installed = true, actual_version = ver, origin = "winget:" .. pkgId .. "=" .. tostring(ver) }
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/winget") then return nil end
            local ok, ver = query_installed(m.channel.package)
            if not ok then return { ok = false, reason = "winget package '" .. tostring(m.channel.package) .. "' removed" } end
            if m.channel.raw_version and m.channel.raw_version ~= "installed" and ver ~= m.channel.raw_version then
                return { ok = false, reason = "winget package '" .. tostring(m.channel.package) .. "' drifted" }
            end
            return { ok = true }
        end

        local api = {
            name = "winget",
            query = query_installed,
            probe_binding = probe_binding,
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = {
                os_pkg_mgr = { winget = { name = "winget", impl = api, priority = 10 } },
                channel = { winget = { name = "winget", impl = api, priority = 10 } },
            },
        }
    end,
}
