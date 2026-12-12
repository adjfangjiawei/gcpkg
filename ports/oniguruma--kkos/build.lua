-- oniguruma 6.9.10 -- gcpkg port definition.
-- Regex engine; CMake build.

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
        "onig",
      },
      binaries = {},
    },
}
