-- mvfst 2026.10.26.00 -- gcpkg port definition.
-- QUIC transport layer for proxygen.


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
        "mvfst",
      },
      binaries = {},
    },
}
