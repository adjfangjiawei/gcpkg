-- cpp-httplib 0.20.1 -- gcpkg port definition.
-- Header-only HTTP/HTTPS library; `tls` feature pulls openssl + zlib.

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
      libs = {},
      binaries = {},
    },
}
