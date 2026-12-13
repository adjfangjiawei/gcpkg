-- vcpkg External Tree Importer Channel (Boundary #47).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")

        local function resolve(ctx, spec, opts)
            opts = opts or {}
            local okR, root = pcall(os.getenv, "VCPKG_ROOT")
            root = opts.vcpkg_root or (okR and root) or ""
            if root == "" or not fs.isdir(root) then
                error("channels/vcpkg: VCPKG_ROOT not set or does not exist")
            end
            local pkgName, triplet = tostring(spec or ""):match("^([^:]+):(.+)$")
            pkgName = pkgName or tostring(spec or "")
            local okT, defTriplet = pcall(os.getenv, "VCPKG_DEFAULT_TRIPLET")
            triplet = triplet or opts.triplet or (okT and defTriplet) or "x64-linux"
            local base = util.join(root:gsub("\\", "/"), "installed", triplet)
            if not fs.isdir(base) then
                error("channels/vcpkg: installed tree not found: " .. base)
            end
            -- Locate package's exact file list from `installed/vcpkg/info/<pkg>_*_<triplet>.list`!
            local infoDir = util.join(root:gsub("\\", "/"), "installed", "vcpkg", "info")
            local owned = {}
            if fs.isdir(infoDir) then
                local escPkg = pkgName:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
                for _, fn in ipairs(fs.listdir(infoDir) or {}) do
                    if fn:match("^" .. escPkg .. "_.*_" .. triplet:gsub("%-", "%%-") .. "%.list$") then
                        for _, rel in ipairs(util.lines(fs.read(util.join(infoDir, fn)) or "")) do
                            local clean = util.trim(rel):gsub("^" .. triplet:gsub("%-", "%%-") .. "/", "")
                            if clean ~= "" then owned[#owned + 1] = util.join(base, clean) end
                        end
                        break
                    end
                end
            end
            if #owned == 0 then
                error("channels/vcpkg: package '" .. pkgName .. "' not found in " .. base)
            end
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.actual_version = triplet
            projected.channel = { provider = "plugins/channels/vcpkg", package = pkgName, triplet = triplet }
            projected.system_effects = { "vcpkg:" .. pkgName .. ":" .. triplet }
            return projected
        end

        local api = { name = "vcpkg", resolve = resolve, install = resolve }
        return {
            api = api,
            services = { channel = { vcpkg = { name = "vcpkg", impl = api, priority = 50 } } },
        }
    end,
}
