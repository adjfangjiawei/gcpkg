-- clipp 1.2.3 -- gcpkg port definition.
-- Header-only command-line argument parser.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "include/clipp.h", dst = "clipp.h" },
          },
        include = "clipp.h",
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
