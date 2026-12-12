-- unity 2.6.0 -- gcpkg port definition.
-- Unity C test framework; static library and headers.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = { CMAKE_BUILD_TYPE = "Release", CMAKE_INSTALL_LIBDIR = "lib" },
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
        "@PREFIX@/include/unity",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "unity",
      },
      binaries = {},
    },
}
