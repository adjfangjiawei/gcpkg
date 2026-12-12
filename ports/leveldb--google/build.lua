-- leveldb 1.23 -- gcpkg port definition.
-- LevelDB key-value store; tests and benchmarks off.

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
        "leveldb",
      },
      binaries = {},
    },
}
