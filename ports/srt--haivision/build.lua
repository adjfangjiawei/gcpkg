-- srt 1.5.4 -- gcpkg port definition.
-- Secure Reliable Transport; encryption off by default, `tls` feature adds openssl.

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
        "srt",
      },
      binaries = {},
    },
}
