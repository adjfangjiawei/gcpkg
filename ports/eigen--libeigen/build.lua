-- eigen 3.4.0 -- gcpkg port definition.
-- Header-only linear algebra; headers land in include/eigen3.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            CMAKE_Fortran_COMPILER_FORCED = "TRUE",
            CMAKE_Fortran_COMPILER_WORKS = "TRUE",
        },
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include/eigen3",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {},
      binaries = {},
    },
}
