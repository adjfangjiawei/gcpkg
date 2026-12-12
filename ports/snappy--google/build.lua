-- snappy 1.2.2 -- gcpkg port definition.
-- Google's fast compressor; static CMake build.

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
        "snappy",
      },
      binaries = {},
    },
}
