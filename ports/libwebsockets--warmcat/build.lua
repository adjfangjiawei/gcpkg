-- libwebsockets 4.3.3 -- gcpkg port definition.
-- Websockets/HTTP on zlib; `tls` feature adds openssl.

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
        "websockets",
      },
      binaries = {},
    },
}
