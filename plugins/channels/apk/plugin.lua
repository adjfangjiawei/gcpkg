-- Alpine Linux APK Channel Plugin (Boundaries #41-#45).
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
            local ver = line:sub(#pkg + 2):gsub("%-r%d+$", "")
            return true, ver ~= "" and ver or line
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.apk) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/apk: invalid package name: " .. tostring(pkg)) end

            local installed, ver = query_installed(pkg)
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: apk package '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                local rc = scope:exec({ apk_bin(), "add", "--no-cache", "--", pkg }, {
                    log = ctx and ctx.log, check = false, clean_env = true,
                })
                if rc ~= 0 then error("E_PRIVILEGE_REQUIRED: apk add failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'") end
                installed, ver = query_installed(pkg)
                if not installed then error("channels/apk: package '" .. pkg .. "' missing after apk add") end
            end

            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and ver and ver ~= "" and not version.satisfies(ver, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: apk package '" .. pkg .. "' version " .. ver .. " violates " .. tostring(verRange))
            end

            local filesOut = scope:capture({ apk_bin(), "info", "-L", "--", pkg }, { clean_env = true })
            local absFiles = {}
            for _, line in ipairs(util.lines(filesOut or "")) do
                local trimmed = util.trim(line)
                if trimmed ~= "" and not trimmed:match("contains:$") then
                    absFiles[#absFiles + 1] = trimmed:sub(1, 1) == "/" and trimmed or ("/" .. trimmed)
                end
            end
            local projected = ext.project_package_files(ctx, absFiles, opts)
            projected.actual_version = ver
            projected.channel = { provider = "plugins/channels/apk", package = pkg, raw_version = ver }
            projected.system_effects = { "apk:" .. pkg }
            return projected
        end

        local api = { name = "apk", query = query_installed, install = install_pkg }
        return {
            api = api,
            services = {
                os_pkg_mgr = { apk = { name = "apk", impl = api, priority = 15 } },
                channel = { apk = { name = "apk", impl = api, priority = 15 } },
            },
        }
    end,
}
