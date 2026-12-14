-- vcpkg External Tree Importer Channel (Boundaries #47, #79).
local util = require("gcpkg.util")

local function pat_escape(s)
    return (tostring(s or ""):gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/vcpkg-cli")

        local function default_triplet()
            local okT, defT = pcall(os.getenv, "VCPKG_DEFAULT_TRIPLET")
            if okT and type(defT) == "string" and defT ~= "" then return defT end
            if util.path_sep() == ";" then return "x64-windows" end
            return "x64-linux"
        end

        local function locate_root(opts)
            if opts and type(opts.vcpkg_root) == "string" and opts.vcpkg_root ~= "" then
                return opts.vcpkg_root
            end
            if cli and type(cli.sdk_root) == "string" and cli.sdk_root ~= "" and fs.isdir(cli.sdk_root) then
                return cli.sdk_root
            end
            if cli and type(cli.bin_map) == "table" and cli.bin_map.vcpkg then
                local cand = util.dirname(cli.bin_map.vcpkg)
                if fs.isdir(util.join(cand, "installed")) then return cand end
            end
            local okR, root = pcall(os.getenv, "VCPKG_ROOT")
            return (okR and type(root) == "string") and root or ""
        end

        local function parse_spec(spec, opts)
            local raw = type(spec) == "table" and (spec.package or spec.vcpkg or spec.name) or spec
            raw = util.trim(tostring(raw or ""))
            local pkgName, triplet = raw:match("^([^:]+):(.+)$")
            pkgName = pkgName or raw
            triplet = triplet or (type(spec) == "table" and spec.triplet) or (opts and opts.triplet) or default_triplet()
            return pkgName, triplet
        end

        local function find_pkg_info(root, pkgName, triplet)
            local normRoot = root:gsub("\\", "/")
            local base = util.join(normRoot, "installed", triplet)
            if not fs.isdir(base) then return nil, nil, base end
            local infoDir = util.join(normRoot, "installed", "vcpkg", "info")
            if not fs.isdir(infoDir) then return nil, nil, base end
            local escPkg = pat_escape(pkgName)
            local escTrip = pat_escape(triplet)
            local entries = fs.listdir(infoDir) or {}
            table.sort(entries)
            for _, fn in ipairs(entries) do
                local ver = fn:match("^" .. escPkg .. "_(.+)_" .. escTrip .. "%.list$")
                if ver then
                    local owned = {}
                    for _, rel in ipairs(util.lines(fs.read(util.join(infoDir, fn)) or "")) do
                        local clean = util.trim(rel):gsub("^" .. escTrip .. "/", "")
                        if clean ~= "" then owned[#owned + 1] = util.join(base, clean) end
                    end
                    return owned, ver, util.join(infoDir, fn)
                end
            end
            return nil, nil, base
        end

        local function resolve(ctx, spec, opts)
            opts = opts or {}
            local root = locate_root(opts)
            if root == "" or not fs.isdir(root) then
                error("channels/vcpkg: VCPKG_ROOT not set and sys-ports/vcpkg-cli has no valid root")
            end
            local pkgName, triplet = parse_spec(spec, opts)
            if pkgName == "" or pkgName:sub(1, 1) == "-" then
                error("channels/vcpkg: invalid package name: " .. tostring(pkgName))
            end
            local owned, pkgVer, listPath = find_pkg_info(root, pkgName, triplet)
            if not owned or #owned == 0 then
                error("channels/vcpkg: package '" .. pkgName .. "' (" .. triplet .. ") not found under " .. root)
            end
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.actual_version = pkgVer or triplet
            projected.external_origin = listPath
            projected.channel = {
                provider = "plugins/channels/vcpkg",
                package = pkgName,
                triplet = triplet,
                raw_version = pkgVer,
                list_path = listPath,
            }
            projected.system_effects = { "vcpkg:" .. pkgName .. ":" .. triplet }
            projected.host_provenance = {
                channel = "plugins/channels/vcpkg",
                ownership = "referenced",
                requested_packages = { pkgName .. ":" .. triplet },
                referenced_packages = { pkgName .. ":" .. triplet },
                installed_packages = {},
                transitive_installed = {},
                host_paths_never_delete = true,
            }
            return projected
        end

        local function probe_binding(_, spec, opts)
            local root = locate_root(opts)
            if root == "" or not fs.isdir(root) then return { installed = false } end
            local pkgName, triplet = parse_spec(spec, opts)
            if pkgName == "" or pkgName:sub(1, 1) == "-" then return { installed = false } end
            local owned, pkgVer, listPath = find_pkg_info(root, pkgName, triplet)
            if not owned or #owned == 0 then return { installed = false } end
            return { installed = true, actual_version = pkgVer or triplet, origin = listPath }
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/vcpkg") then return nil end
            if m.channel.list_path and not fs.isfile(m.channel.list_path) then
                return { ok = false, reason = "vcpkg package list vanished: " .. tostring(m.channel.list_path) }
            end
            return { ok = true }
        end

        local api = { name = "vcpkg", resolve = resolve, install = resolve, probe_binding = probe_binding }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = { channel = { vcpkg = { name = "vcpkg", impl = api, priority = 50 } } },
        }
    end,
}
