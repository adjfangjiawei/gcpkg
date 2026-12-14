-- Arch Linux / MSYS2 Pacman Channel Plugin (Boundaries #41-#45, #79).
local util = require("gcpkg.util")
local version = require("gcpkg.version")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/pacman-cli")

        local function pacman_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.pacman then return cli.bin_map.pacman end
            if cli and cli.prefix then
                for _, n in ipairs({ "pacman", "pacman.exe" }) do
                    local cand = util.join(cli.prefix, "bin", n)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: pacman missing from installed sys-ports/pacman-cli")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ pacman_bin(), "-Q", "--", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local rawVer = util.trim(out):match("^%S+%s+(%S+)")
            return rawVer ~= nil, rawVer
        end

        local function snapshot_installed()
            local out, code = scope:capture({ pacman_bin(), "-Qq" }, { clean_env = true })
            local set = {}
            if code == 0 and out then
                for _, line in ipairs(util.lines(out)) do
                    local n = util.trim(line)
                    if n ~= "" then set[n] = true end
                end
            end
            return set
        end

        local function with_host_lock(ctx, fn)
            local lockBase = ctx and ctx.cache_dir
            if lockBase and lockBase ~= "" and type(fs.with_lock) == "function" then
                return fs.with_lock(util.join(lockBase, ".locks", "host-channel-pacman.lock"), fn, { exclusive = true, blocking = true })
            end
            return fn()
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.pacman) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/pacman: invalid package name: " .. tostring(pkg)) end

            local snapAt = os.time()
            local installed, rawVer = query_installed(pkg)
            local beforeSet, afterSet
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: pacman package '" .. pkg
                          .. "' not installed; pass --allow-host-install or run: sudo pacman -S --needed " .. pkg)
                end
                with_host_lock(ctx, function()
                    installed, rawVer = query_installed(pkg)
                    if installed then
                        beforeSet = { [pkg] = true }
                        afterSet = { [pkg] = true }
                        return
                    end
                    beforeSet = snapshot_installed()
                    local rc = scope:exec({ pacman_bin(), "-S", "--noconfirm", "--needed", "--", pkg }, {
                        log = ctx and ctx.log, check = false, clean_env = true,
                    })
                    if rc ~= 0 then error("E_PRIVILEGE_REQUIRED: pacman -S failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'") end
                    installed, rawVer = query_installed(pkg)
                    if not installed then error("channels/pacman: package '" .. pkg .. "' missing after pacman -S") end
                    afterSet = snapshot_installed()
                end)
            else
                beforeSet = { [pkg] = true }
                afterSet = { [pkg] = true }
            end

            local normVer = tostring(rawVer or ""):gsub("^%d+:", ""):gsub("%-.*$", "")
            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and normVer ~= "" and not version.satisfies(normVer, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: pacman package '" .. pkg .. "' version " .. normVer .. " violates " .. tostring(verRange))
            end

            local filesOut, fCode = scope:capture({ pacman_bin(), "-Qlq", "--", pkg }, { clean_env = true })
            if fCode ~= 0 then error("channels/pacman: pacman -Qlq failed for '" .. pkg .. "'") end
            local projected = ext.project_package_files(ctx, util.lines(filesOut or ""), opts)
            projected.actual_version = normVer ~= "" and normVer or rawVer
            projected.external_origin = "pacman:" .. pkg .. "=" .. tostring(rawVer)
            projected.channel = { provider = "plugins/channels/pacman", package = pkg, raw_version = rawVer }
            projected.system_effects = { "pacman:" .. pkg }
            projected.host_provenance = ext.build_host_provenance(
                "plugins/channels/pacman",
                { pkg },
                beforeSet,
                afterSet,
                ctx and ctx.prev_host_provenance,
                { snapshot_before_at = snapAt }
            )
            return projected
        end

        local function uninstall_host_pkgs(_, pkgNames, opts)
            opts = opts or {}
            local willRemove, removed, kept = {}, {}, {}
            for _, rawPkg in ipairs(pkgNames or {}) do
                local pkg = util.trim(tostring(rawPkg or ""))
                if pkg ~= "" and pkg:sub(1, 1) ~= "-" then
                    local okInst = query_installed(pkg)
                    if not okInst then
                        kept[#kept + 1] = { package = pkg, reason = "not installed on host" }
                    else
                        local qiOut, qiCode = scope:capture({ pacman_bin(), "-Qi", "--", pkg }, { env = { LC_ALL = "C" }, clean_env = true })
                        local reqBy = (qiCode == 0 and qiOut) and tostring(qiOut):match("Required By%s*:%s*([^\r\n]+)") or nil
                        reqBy = util.trim(reqBy or "")
                        if reqBy ~= "" and reqBy ~= "None" then
                            kept[#kept + 1] = { package = pkg, reason = "still required by host package(s): " .. reqBy }
                        elseif opts.dry_run then
                            willRemove[#willRemove + 1] = pkg
                        else
                            local rc = scope:exec({ pacman_bin(), "-R", "--noconfirm", "--", pkg }, { check = false, clean_env = true })
                            if rc == 0 then removed[#removed + 1] = pkg
                            else kept[#kept + 1] = { package = pkg, reason = "pacman -R failed (exit " .. tostring(rc) .. ")" } end
                        end
                    end
                end
            end
            return { will_remove = willRemove, removed = removed, kept = kept }
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/pacman") then return nil end
            local ok, rawVer = query_installed(m.channel.package)
            if not ok then return { ok = false, reason = "pacman package '" .. tostring(m.channel.package) .. "' removed" } end
            if m.channel.raw_version and rawVer ~= m.channel.raw_version then
                return { ok = false, reason = "pacman package '" .. tostring(m.channel.package) .. "' drifted" }
            end
            return { ok = true }
        end

        local function probe_binding(_, pkgSpec)
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.pacman) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then return { installed = false } end
            local ok, rawVer = query_installed(pkg)
            if not ok then return { installed = false } end
            local normVer = tostring(rawVer or ""):gsub("^%d+:", ""):gsub("%-.*$", "")
            return {
                installed = true,
                actual_version = normVer ~= "" and normVer or rawVer,
                origin = "pacman:" .. pkg .. "=" .. tostring(rawVer),
            }
        end

        local api = {
            name = "pacman",
            query = query_installed,
            probe_binding = probe_binding,
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = {
                os_pkg_mgr = { pacman = { name = "pacman", impl = api, priority = 30 } },
                channel = { pacman = { name = "pacman", impl = api, priority = 30 } },
            },
        }
    end,
}
