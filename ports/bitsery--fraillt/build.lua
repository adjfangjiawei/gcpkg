-- bitsery 5.2.5 -- gcpkg port definition.
-- Header-only binary serialization; whole bitsery/ tree installed.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "include/bitsery", dst = "bitsery" },
          },
        include = "bitsery/bitsery.h",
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
