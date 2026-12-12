-- libmaxminddb 1.12.2 -- gcpkg port definition.
-- MaxMind DB / GeoIP reader.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "maxminddb",
      },
      binaries = {},
    },
}
