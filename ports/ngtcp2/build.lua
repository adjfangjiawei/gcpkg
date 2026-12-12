-- ngtcp2 1.16.0 -- gcpkg port definition.
-- QUIC library; `tls` feature pulls in the existing openssl port.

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
        "ngtcp2",
      },
      binaries = {},
    },
}
