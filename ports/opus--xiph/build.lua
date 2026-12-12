-- opus 1.5.2 -- gcpkg port definition.
-- Opus audio codec; CMake build (tarball also has autotools/meson).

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
        "opus",
      },
      binaries = {},
    },
}
