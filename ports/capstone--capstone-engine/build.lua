-- capstone 5.0.3 -- gcpkg port definition.
-- Disassembly framework; static library only.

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
        "capstone",
      },
      binaries = {},
    },
}
