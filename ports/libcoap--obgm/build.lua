-- libcoap 4.3.5 -- gcpkg port definition.
-- CoAP RFC 7252; static libcoap-3, DTLS off by default.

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
        "coap-3",
      },
      binaries = {},
    },
}
