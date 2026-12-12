-- cmocka 1.1.7 -- gcpkg port definition.
-- cmocka C mocking framework; static library.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = { CMAKE_BUILD_TYPE = "Release", CMAKE_INSTALL_LIBDIR = "lib" },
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
        "cmocka",
      },
      binaries = {},
    },
}
