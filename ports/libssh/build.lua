-- libssh 0.11.1 -- gcpkg port definition.
-- SSH2 on the existing openssl + zlib ports.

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
        "ssh",
      },
      binaries = {},
    },
}
