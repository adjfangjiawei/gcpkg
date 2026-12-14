-- taglib 2.0.2 -- gcpkg port definition.
-- ZERO vendored 3rdparty/utfcpp download: strictly consumes canonical `ports/utfcpp--nemtrif`
-- and `ports/zlib--madler` from the Store!
local util = require("gcpkg.util")
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = function(ctx)
            local t = {
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_FIND_PACKAGE_PREFER_CONFIG = "TRUE",
            }
            local prefixes = {}
            local z = ctx.dep("ports/zlib--madler") or ctx.dep("zlib")
            if z and z.prefix then
                t.ZLIB_ROOT = z.prefix
                prefixes[#prefixes + 1] = z.prefix
            end
            local utf = ctx.dep("ports/utfcpp--nemtrif") or ctx.dep("utfcpp")
            if utf and utf.prefix then
                t.utf8cpp_ROOT = utf.prefix
                prefixes[#prefixes + 1] = utf.prefix
            end
            if #prefixes > 0 then
                t.CMAKE_PREFIX_PATH = table.concat(prefixes, ";")
            end
            return t
        end,
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/taglib" },
        libdirs = { "@LIBDIR@" },
        libs = { "tag" },
        binaries = {},
    },
}
