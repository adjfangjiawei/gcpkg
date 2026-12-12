-- mimalloc 2.1.2 -- gcpkg port definition.
-- Microsoft mimalloc allocator; static library.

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
        "mimalloc",
      },
      binaries = {},
    },
}
