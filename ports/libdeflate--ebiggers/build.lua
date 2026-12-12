-- libdeflate 1.26 -- gcpkg port definition.
-- libdeflate 1.26 ships CMakeLists.txt only (no top-level Makefile).

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "deflate",
      },
      binaries = {},
    },
}
