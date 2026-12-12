-- maddy 1.6.0 -- gcpkg port definition.
-- Header-only C++ Markdown parser; whole maddy/ tree installed.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "include/maddy", dst = "maddy" },
          },
        include = "maddy/parser.h",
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
