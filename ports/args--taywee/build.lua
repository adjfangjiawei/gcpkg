-- args 6.6.1 -- gcpkg port definition.
-- Header-only C++ command-line argument parser.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "args.hxx", dst = "args.hxx" },
          },
        include = "args.hxx",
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
