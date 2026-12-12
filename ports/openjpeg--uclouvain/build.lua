-- openjpeg 2.5.3 -- gcpkg port definition.
-- OpenJPEG JPEG-2000 codec; static library only.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = { CMAKE_BUILD_TYPE = "Release", CMAKE_INSTALL_LIBDIR = "lib" },
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
        "@PREFIX@/include/openjpeg-2.5",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "openjp2",
      },
      binaries = {},
    },
}
