-- yyjson 0.10.0 -- gcpkg port definition.
-- Fast JSON reader/writer; CMake.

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
        "yyjson",
      },
      binaries = {},
    },
}
