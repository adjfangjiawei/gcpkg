-- miniz 3.0.2 -- gcpkg port definition.
-- Single-file zlib/zip replacement.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
        "@PREFIX@/include/miniz",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "miniz",
      },
      binaries = {},
    },
}
