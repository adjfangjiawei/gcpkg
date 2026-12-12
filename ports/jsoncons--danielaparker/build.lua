-- jsoncons 1.10.0 -- gcpkg port definition.
-- Header-only JSON, JSON Pointer, JSON Patch and CBOR library.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "include/jsoncons", dst = "jsoncons" },
          },
        include = "jsoncons/json.hpp",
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
