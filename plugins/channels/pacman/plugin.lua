-- Arch Linux / MSYS2 Pacman Channel Plugin (Boundaries #41-#45).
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
                local cand = util.join(cli.prefix, "bin", "pacman")
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: pacman missing from installed sys-ports/pacman-cli")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ pacman_bin(), "-Q", "--", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local rawVer = util.trim(out):match("^%S+%s+(%S+)")
            return rawVer ~= nil, rawVer
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.pacman) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/pacman: invalid package name: " .. tostring(pkg)) end

            local installed, rawVer = query_installed(pkg)
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: pacman package '" .. pkg
                          .. "' not installed; pass --allow-host-install or run: sudo pacman -S --needed " .. pkg)
                end
                local rc = scope:exec({ pacman_bin(), "-S", "--noconfirm", "--needed", "--", pkg }, {
                    log = ctx and ctx.log, check = false, clean_env = true,
                })
                if rc ~= 0 then error("E_PRIVILEGE_REQUIRED: pacman -S failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'") end
                installed, rawVer = query_installed(pkg)
                if not installed then error("channels/pacman: package '" .. pkg .. "' missing after pacman -S") end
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
            projected.channel = { provider = "plugins/channels/pacman", package = pkg, raw_version = rawVer }
            projected.system_effects = { "pacman:" .. pkg }
            return projected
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

        local api = { name = "pacman", query = query_installed, install = install_pkg }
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
