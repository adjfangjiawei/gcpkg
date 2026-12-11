-- tinyxml2 10.0.0 -- gcpkg port definition.
-- Small C++ XML parser; tests off.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "tinyxml2--leethomason",
    version = "10.0.0",
    license = "Zlib",
    homepage = "https://github.com/leethomason/tinyxml2",
    description = "Simple, small, efficient C++ XML parser",
    source = {
        url = "https://codeload.github.com/leethomason/tinyxml2/tar.gz/refs/tags/10.0.0",
        sha256 = "3bdf15128ba16686e69bce256cc468e76c7b94ff2c7f391cc5ec09e40bff3839",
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
        "tinyxml2",
      },
      binaries = {},
    },
}
