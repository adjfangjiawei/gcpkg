-- Install channel plugin: pkgconfig
local util = require("gcpkg.util")

local M = { name = "pkgconfig", kind = "foreign" }

function M.probe()
    if gcpkg.have("pkg-config") then
        return true, gcpkg.capture({ "pkg-config", "--version" }):gsub("%s+$", "")
    end
    return false, "pkg-config not found"
end

function M.resolve(name, cfg)
    local flags, code = gcpkg.capture({ "pkg-config", "--cflags", "--libs", name })
    if code ~= 0 then
        error("pkg-config cannot resolve '" .. tostring(name) .. "'")
    end
    local version = gcpkg.capture({ "pkg-config", "--modversion", name }):gsub("%s+$", "")
    local includes, libdirs, libs, defines, others = {}, {}, {}, {}, {}
    for _, f in ipairs(util.split(flags)) do
        if f:sub(1, 2) == "-I" then includes[#includes + 1] = f:sub(3)
        elseif f:sub(1, 2) == "-D" then defines[#defines + 1] = f:sub(3)
        elseif f:sub(1, 2) == "-L" then libdirs[#libdirs + 1] = f:sub(3)
        elseif f:sub(1, 2) == "-l" then libs[#libs + 1] = f:sub(3)
        else others[#others + 1] = f end
    end
    return {
        schema = 1,
        external = true,
        name = "pkgconfig:" .. name,
        key = "pkgconfig-" .. name,
        version = version ~= "" and version or "system",
        includes = util.uniq(includes),
        libdirs = util.uniq(libdirs),
        libs = util.uniq(libs),
        defines = util.uniq(defines),
        link_flags = util.uniq(others),
        binaries = {}, deps = {}, features = {}, provides = {},
    }
end

return M
