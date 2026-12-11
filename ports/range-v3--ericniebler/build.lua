-- range-v3 0.12.0 -- gcpkg port definition.
-- Header-only C++ ranges; tests/examples/docs disabled.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "range-v3--ericniebler",
    version = "0.12.0",
    license = "BSL-1.0",
    homepage = "https://github.com/ericniebler/range-v3",
    description = "Header-only C++ ranges library",
    source = {
        url = "https://codeload.github.com/ericniebler/range-v3/tar.gz/refs/tags/0.12.0",
        sha256 = "015adb2300a98edfceaf0725beec3337f542af4915cec4d0b89fa0886f4ba9cb",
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
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {},
      binaries = {},
    },
}
