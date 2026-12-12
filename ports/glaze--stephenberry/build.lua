-- glaze 9.1.0 -- gcpkg port definition.
-- Header-only C++23 JSON and binary serialization; probe uses -std=c++23.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "include/glaze", dst = "glaze" },
          },
        include = "glaze/glaze.hpp",
        flags = {
            "-std=c++23",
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
