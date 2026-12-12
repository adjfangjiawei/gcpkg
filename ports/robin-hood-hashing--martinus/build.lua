-- robin-hood-hashing 3.11.5 -- gcpkg port definition.
-- Header-only robin-hood hash map and set.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "src/include/robin_hood.h", dst = "robin_hood.h" },
          },
        include = "robin_hood.h",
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
