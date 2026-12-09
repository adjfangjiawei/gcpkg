-- libwebp 1.5.0 -- gcpkg port definition.
-- WebP image codec; all command-line tools disabled.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libwebp",
    version = "1.5.0",
    license = "BSD-3-Clause",
    homepage = "https://developers.google.com/speed/webp",
    description = "WebP image codec",
    source = {
        url = "https://codeload.github.com/webmproject/libwebp/tar.gz/refs/tags/v1.5.0",
        sha256 = "668c9aba45565e24c27e17f7aaf7060a399f7f31dba6c97a044e1feacb930f37",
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
        "webp",
        "webpmux",
        "webpdemux",
      },
      binaries = {},
    },
}
