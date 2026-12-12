-- libbase64 0.5.2 -- gcpkg port definition.
-- SIMD base64 codec; CMake (also ships a hand-written Makefile).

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
        "base64",
      },
      binaries = {},
    },
}
