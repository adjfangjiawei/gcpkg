-- argparse 3.2 -- gcpkg port definition.
-- Header-only C++ argument parser.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        -- Explicit results, like ports/sdl3/build.lua: upstream has only three
        -- options and target_compile_features(cxx_std_17); no check_* probes.
        defines = { CMAKE_BUILD_TYPE = "Release", CMAKE_INSTALL_LIBDIR = "lib", CMAKE_CXX_STANDARD = "17" },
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
