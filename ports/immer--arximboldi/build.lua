-- immer 0.9.1 -- gcpkg port definition.
-- Header-only immutable and persistent data structures.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "immer", dst = "immer" },
          },
        include = "immer/vector.hpp",
        flags = {
            "-std=c++17",
          },
        license_files = {
            "LICENSE",
          },
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = {},
      binaries = {},
    },
}
