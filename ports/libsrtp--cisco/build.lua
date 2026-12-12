-- libsrtp 2.6.0 -- gcpkg port definition.
-- Secure RTP; `openssl` feature enables the OpenSSL crypto engine.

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
        "srtp2",
      },
      binaries = {},
    },
}
