-- Debian/Ubuntu APT Channel Plugin (Boundaries #41-#45).
-- 1. Strictly uses `dpkg-query` & `apt-get` from declared `sys-ports/apt-cli` (ZERO bare host PATH!).
-- 2. Idempotent check-first: if `dpkg-query -W` reports `install ok installed`, ZERO `apt-get install`,
--    ZERO root needed, 100% offline!
-- 3. If not installed: requires `ctx.allow_host_install == true` (`E_HOST_MUTATION_FORBIDDEN`) and
--    root or `sys-ports/sudo-cli` (`E_PRIVILEGE_REQUIRED`).
-- 4. Projects ONLY files listed by `dpkg-query -L <pkg>` (following split `-dev` `.so` symlinks!)
--    into `<ctx.prefix>`, NEVER exports bare `/usr/include` or `/usr/lib`!
local util = require("gcpkg.util")
local version = require("gcpkg.version")

local function normalize_deb_version(raw)
    local v = util.trim(tostring(raw or ""))
    v = v:gsub("^%d+:", "")          -- strip Debian epoch (`1:1.3.1-1ubuntu2` -> `1.3.1-1ubuntu2`)
    v = v:gsub("%-.*$", "")          -- strip Debian revision
    v = v:gsub("%+dfsg.*$", ""):gsub("~.*$", "")
    return v
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local aptCli = scope:dep("sys-ports/apt-cli")

        local function tool(name)
            if aptCli and type(aptCli.bin_map) == "table" and aptCli.bin_map[name] then
                return aptCli.bin_map[name]
            end
            if aptCli and aptCli.prefix then
                local cand = util.join(aptCli.prefix, "bin", name)
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: '" .. name .. "' missing from installed sys-ports/apt-cli")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({
                tool("dpkg-query"), "-W", "-f=${Status}\t${Version}\n", "--", pkg,
            }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local status, rawVer = out:match("^([^\t]+)\t([^\r\n]+)")
            if status and status:find("install ok installed", 1, true) then
                return true, util.trim(rawVer or "")
            end
            return false, nil
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.apt) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then
                error("channels/apt: invalid package name: " .. tostring(pkg))
            end

            local installed, rawVer = query_installed(pkg)
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: Debian package '" .. pkg
                          .. "' is not installed on host; re-run with --allow-host-install or install manually: sudo apt-get install -y " .. pkg)
                end
                local cmd = { tool("apt-get"), "install", "-y", "--", pkg }
                local sudoDep = scope:dep("sys-ports/sudo-cli")
                if sudoDep and sudoDep.bin_map and sudoDep.bin_map.sudo then
                    table.insert(cmd, 1, "-n")
                    table.insert(cmd, 1, sudoDep.bin_map.sudo)
                end
                local rc = scope:exec(cmd, {
                    env = { DEBIAN_FRONTEND = "noninteractive" },
                    log = ctx and ctx.log,
                    check = false,
                    clean_env = true,
                })
                if rc ~= 0 then
                    error("E_PRIVILEGE_REQUIRED: apt-get install failed (exit " .. tostring(rc)
                          .. ") for '" .. pkg .. "' (run as root or install sys-ports/sudo-cli)")
                end
                installed, rawVer = query_installed(pkg)
                if not installed then
                    error("channels/apt: package '" .. pkg .. "' still not present after apt-get install")
                end
            end

            local normVer = normalize_deb_version(rawVer)
            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and normVer ~= "" and not version.satisfies(normVer, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: apt package '" .. pkg .. "' version " .. normVer
                      .. " (raw " .. tostring(rawVer) .. ") violates required range " .. tostring(verRange))
            end

            local filesOut, fCode = scope:capture({ tool("dpkg-query"), "-L", "--", pkg }, { clean_env = true })
            if fCode ~= 0 then
                error("channels/apt: dpkg-query -L failed for '" .. pkg .. "'")
            end
            local projected = ext.project_package_files(ctx, util.lines(filesOut or ""), opts)
            projected.actual_version = normVer ~= "" and normVer or rawVer
            projected.channel = { provider = "plugins/channels/apt", package = pkg, raw_version = rawVer }
            projected.system_effects = { "apt:" .. pkg }
            return projected
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/apt") then
                return nil
            end
            local ok, rawVer = query_installed(m.channel.package)
            if not ok then
                return { ok = false, reason = "apt package '" .. tostring(m.channel.package) .. "' was removed from host" }
            end
            if m.channel.raw_version and rawVer ~= m.channel.raw_version then
                return { ok = false, reason = "apt package '" .. tostring(m.channel.package) .. "' drifted (" .. tostring(m.channel.raw_version) .. " -> " .. tostring(rawVer) .. ")" }
            end
            return { ok = true }
        end

        local api = { name = "apt", query = query_installed, install = install_pkg }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = {
                os_pkg_mgr = { apt = { name = "apt", impl = api, priority = 10 } },
                channel = { apt = { name = "apt", impl = api, priority = 10 } },
            },
        }
    end,
}
