-- libdwarf 0.11.1 -- gcpkg port definition.
-- DWARF reader; `compression` feature pulls zlib + zstd.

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
        "dwarf",
      },
      binaries = {},
    },
}
