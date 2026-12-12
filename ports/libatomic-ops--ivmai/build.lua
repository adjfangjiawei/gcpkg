-- libatomic-ops 7.8.2 -- gcpkg port definition.
-- Atomic memory update primitives; static build.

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
        "atomic_ops",
      },
      binaries = {},
    },
}
