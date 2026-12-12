-- utf8proc 2.12.0 -- gcpkg port definition.
-- Unicode normalization; CMake build.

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
        "utf8proc",
      },
      binaries = {},
    },
}
