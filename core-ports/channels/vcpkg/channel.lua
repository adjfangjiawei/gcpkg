-- Install channel plugin: vcpkg
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

local M = { name = "vcpkg", kind = "foreign" }

function M.probe()
    local root = gcpkg.sys.getenv("VCPKG_ROOT")
    return root ~= nil and fs.isdir(root), root or "VCPKG_ROOT is unset"
end

function M.resolve(name, cfg)
    local root = gcpkg.sys.getenv("VCPKG_ROOT")
    local triplet = gcpkg.sys.getenv("VCPKG_DEFAULT_TRIPLET") or "x64-linux"
    if not root then
        error("vcpkg channel requires VCPKG_ROOT")
    end
    local base = util.join(root, "installed", triplet)
    if not fs.isdir(base) then
        error("vcpkg installed tree not found: " .. base)
    end
    local includes = { util.join(base, "include") }
    local libdirs = { util.join(base, "lib"), util.join(base, "debug", "lib") }
    local libs, defines, others = {}, {}, {}
    local pcDir = util.join(base, "lib", "pkgconfig")
    if gcpkg.have("pkg-config") and fs.isdir(pcDir) then
        local flags, code = gcpkg.capture(
            { "pkg-config", "--cflags", "--libs", name },
            { env = { PKG_CONFIG_LIBDIR = pcDir, PKG_CONFIG_PATH = pcDir } }
        )
        if code == 0 and flags and flags ~= "" then
            for _, f in ipairs(util.split(flags)) do
                if f:sub(1, 2) == "-I" then includes[#includes + 1] = f:sub(3)
                elseif f:sub(1, 2) == "-D" then defines[#defines + 1] = f:sub(3)
                elseif f:sub(1, 2) == "-L" then libdirs[#libdirs + 1] = f:sub(3)
                elseif f:sub(1, 2) == "-l" then libs[#libs + 1] = f:sub(3)
                else others[#others + 1] = f end
            end
        end
    end
    return {
        schema = 1,
        external = true,
        name = "vcpkg:" .. name,
        key = "vcpkg-" .. name,
        version = triplet,
        prefix = base,
        includes = util.uniq(includes),
        libdirs = util.uniq(libdirs),
        libs = util.uniq(libs),
        defines = util.uniq(defines),
        link_flags = util.uniq(others),
        binaries = {}, deps = {}, features = {}, provides = {},
    }
end

return M
