-- libwebsockets 4.3.3 -- gcpkg port definition.
-- Websockets/HTTP on zlib; `tls` feature adds openssl.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libwebsockets--warmcat",
    version = "4.3.3",
    license = "MIT",
    homepage = "https://libwebsockets.org",
    description = "Lightweight C websockets/http library",
    source = {
        url = "https://codeload.github.com/warmcat/libwebsockets/tar.gz/refs/tags/v4.3.3",
        sha256 = "6fd33527b410a37ebc91bb64ca51bdabab12b076bc99d153d7c5dd405e4bdf90",
        strip = 1,
    },
    dependencies = {
        "zlib--madler",
      },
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
