-- unity 2.6.0 -- gcpkg port definition.
-- Unity C test framework; static library and headers.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "unity--throwtheswitch",
    version = "2.6.1",
    license = "MIT",
    homepage = "https://github.com/ThrowTheSwitch/Unity",
    description = "Embedded C unit test framework",
    source = {
        url = "https://codeload.github.com/ThrowTheSwitch/Unity/tar.gz/refs/tags/v2.6.1",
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
