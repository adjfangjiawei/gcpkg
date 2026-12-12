-- libuv 1.53.0 -- gcpkg port definition.
-- Cross-platform async I/O; CMake build.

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
        "uv",
      },
      binaries = {},
    },
}
