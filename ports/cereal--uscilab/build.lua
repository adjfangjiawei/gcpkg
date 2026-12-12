-- cereal 1.3.2 -- gcpkg port definition.
-- Header-only C++ serialization; just upstream install rules.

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
      libs = {},
      binaries = {},
    },
}
