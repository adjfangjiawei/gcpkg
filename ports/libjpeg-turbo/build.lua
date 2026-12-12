-- libjpeg-turbo 3.2.1 -- gcpkg port definition.
-- SIMD JPEG codec; CMake build.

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
        "jpeg",
        "turbojpeg",
      },
      binaries = {},
    },
}
