-- libzip 1.11.3 -- gcpkg port definition.
-- ZIP library on the existing zlib port; `openssl` feature adds openssl.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libzip--nih-at",
    version = "1.11.3",
    license = "BSD-3-Clause",
    homepage = "https://libzip.org",
    description = "ZIP archive reading/writing on zlib",
    source = {
        url = "https://codeload.github.com/nih-at/libzip/tar.gz/refs/tags/v1.11.3",
        sha256 = "61bcfa2a852b59b7dc31a5c59c244a49a196df075805cfe6c1cfd09b3247990a",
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
        "zip",
      },
      binaries = {},
    },
}
