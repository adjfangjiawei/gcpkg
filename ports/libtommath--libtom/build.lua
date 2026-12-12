-- libtommath 1.3.0 -- gcpkg port definition.
-- Multiple-precision integers; CMake output name tommath.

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
        "tommath",
      },
      binaries = {},
    },
}
