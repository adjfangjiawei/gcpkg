-- Windows Package Manager (winget) Channel Plugin (Boundaries #41-#45).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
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
                local ver = out:match(pkgId:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1") .. "%s+([%d%.%w%-]+)")
                return true, ver or "installed"
            end
            return false, nil
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkgId = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.winget) or tostring(pkgSpec or "")
            if pkgId == "" then error("channels/winget: empty package ID") end

            local installed, ver = query_installed(pkgId)
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: winget package '" .. pkgId .. "' not installed; pass --allow-host-install")
                end
                scope:exec({
                    winget_bin(), "install", "--id", pkgId, "--exact", "--silent",
                    "--accept-package-agreements", "--accept-source-agreements",
                }, { log = ctx and ctx.log, clean_env = true })
                installed, ver = query_installed(pkgId)
            end
            return {
                scope = "system",
                portable = false,
                actual_version = ver,
                channel = { provider = "plugins/channels/winget", package = pkgId, raw_version = ver },
                system_effects = { "winget:" .. pkgId },
                includes = {}, libdirs = {}, binaries = {}, libs = {},
            }
        end

        local api = { name = "winget", query = query_installed, install = install_pkg }
        return {
            api = api,
            services = {
                os_pkg_mgr = { winget = { name = "winget", impl = api, priority = 10 } },
                channel = { winget = { name = "winget", impl = api, priority = 10 } },
            },
        }
    end,
}
