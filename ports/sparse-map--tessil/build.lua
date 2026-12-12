-- sparse-map 0.7.0 -- gcpkg port definition.
-- Header-only sparse hash map and set.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "include/tsl", dst = "tsl" },
          },
        include = "tsl/sparse_map.h",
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
