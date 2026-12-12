-- libzip 1.11.3 -- gcpkg port definition.
-- ZIP library on the existing zlib port; `openssl` feature adds openssl.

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
        "zip",
      },
      binaries = {},
    },
}
