-- FreeBSD `pkg` Channel Plugin (Boundaries #41-#45, #64).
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
            local out, code = scope:capture({ pkg_bin(), "query", "%v", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local v = util.trim(out)
            return v ~= "", v
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.pkg) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/pkg: invalid package: " .. tostring(pkg)) end

            local installed, rawVer = query_installed(pkg)
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: FreeBSD pkg '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                local rc = scope:exec({ pkg_bin(), "install", "-y", pkg }, { log = ctx and ctx.log, check = false, clean_env = true })
                if rc ~= 0 then error("E_PRIVILEGE_REQUIRED: pkg install failed (exit " .. tostring(rc) .. ")") end
                installed, rawVer = query_installed(pkg)
                if not installed then error("channels/pkg: package '" .. pkg .. "' missing after pkg install") end
            end

            local normVer = tostring(rawVer or ""):gsub("_%d+$", ""):gsub(",%d+$", "")
            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and normVer ~= "" and not version.satisfies(normVer, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: FreeBSD pkg '" .. pkg .. "' version " .. normVer .. " violates " .. tostring(verRange))
            end

            local filesOut = scope:capture({ pkg_bin(), "info", "-l", pkg }, { clean_env = true })
            local owned = {}
            for _, line in ipairs(util.lines(filesOut or "")) do
                local t = util.trim(line)
                if t:sub(1, 1) == "/" then owned[#owned + 1] = t end
            end
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.actual_version = normVer ~= "" and normVer or rawVer
            projected.channel = { provider = "plugins/channels/pkg", package = pkg, raw_version = rawVer }
            projected.system_effects = { "pkg:" .. pkg }
            return projected
        end

        local api = { name = "pkg", query = query_installed, install = install_pkg }
        return {
            api = api,
            services = {
                os_pkg_mgr = { pkg = { name = "pkg", impl = api, priority = 10 } },
                channel = { pkg = { name = "pkg", impl = api, priority = 10 } },
            },
        }
    end,
}
