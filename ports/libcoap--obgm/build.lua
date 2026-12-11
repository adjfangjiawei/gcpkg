-- libcoap 4.3.5 -- gcpkg port definition.
-- CoAP RFC 7252; static libcoap-3, DTLS off by default.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libcoap--obgm",
    version = "4.3.5",
    license = "BSD-2-Clause",
    homepage = "https://github.com/obgm/libcoap",
    description = "CoAP (RFC 7252) client/server library",
    source = {
        url = "https://codeload.github.com/obgm/libcoap/tar.gz/refs/tags/v4.3.5",
        sha256 = "a417ed26ec6c95c041b42353b5b6fad1602e2bf42a6e26c09863450e227b7b5f",
        strip = 1,
    },
    dependencies = {},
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
