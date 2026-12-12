-- argh 1.3.2 -- gcpkg port definition.
-- Header-only minimalist command-line argument parser.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "argh.h", dst = "argh.h" },
          },
        include = "argh.h",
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
