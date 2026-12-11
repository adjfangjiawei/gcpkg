-- openjpeg 2.5.3 -- gcpkg port definition.
-- OpenJPEG JPEG-2000 codec; static library only.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "openjpeg--uclouvain",
    version = "2.5.3",
    license = "BSD-2-Clause",
    homepage = "https://www.openjpeg.org",
    description = "JPEG 2000 codec library",
    source = {
        url = "https://codeload.github.com/uclouvain/openjpeg/tar.gz/refs/tags/v2.5.3",
        sha256 = "368fe0468228e767433c9ebdea82ad9d801a3ad1e4234421f352c8b06e7aa707",
        strip = 1,
    },
    dependencies = {},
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
