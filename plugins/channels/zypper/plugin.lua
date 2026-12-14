-- openSUSE / SLES Zypper Channel Plugin (Boundaries #41-#45).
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

        local function query_installed(pkg)
            local out, code = scope:capture({ tool("rpm"), "-q", "--qf", "%{VERSION}\n", "--", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            return true, util.trim(out)
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.zypper) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/zypper: invalid package name: " .. tostring(pkg)) end

            local installed, ver = query_installed(pkg)
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: zypper package '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                local rc = scope:exec({ tool("zypper"), "--non-interactive", "install", "--", pkg }, {
                    log = ctx and ctx.log, check = false, clean_env = true,
                })
                if rc ~= 0 then error("E_PRIVILEGE_REQUIRED: zypper install failed (exit " .. tostring(rc) .. ")") end
                installed, ver = query_installed(pkg)
                if not installed then error("channels/zypper: package '" .. pkg .. "' missing after zypper install") end
            end

            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and ver and ver ~= "" and not version.satisfies(ver, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: zypper package '" .. pkg .. "' version " .. ver .. " violates " .. tostring(verRange))
            end

            local filesOut = scope:capture({ tool("rpm"), "-ql", "--", pkg }, { clean_env = true })
            local projected = ext.project_package_files(ctx, util.lines(filesOut or ""), opts)
            projected.actual_version = ver
            projected.channel = { provider = "plugins/channels/zypper", package = pkg, raw_version = ver }
            projected.system_effects = { "zypper:" .. pkg }
            return projected
        end

        local api = { name = "zypper", query = query_installed, install = install_pkg }
        return {
            api = api,
            services = {
                os_pkg_mgr = { zypper = { name = "zypper", impl = api, priority = 40 } },
                channel = { zypper = { name = "zypper", impl = api, priority = 40 } },
            },
        }
    end,
}
