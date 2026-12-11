-- date 3.0.3 -- gcpkg port definition.
-- Header-only C++ date/time library; tz library off.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "date--howardhinnant",
    version = "3.0.3",
    license = "MIT",
    homepage = "https://github.com/HowardHinnant/date",
    description = "Header-only C++ date and time-zone library",
    source = {
        url = "https://codeload.github.com/HowardHinnant/date/tar.gz/refs/tags/v3.0.3",
        sha256 = "30de45a34a2605cca33a993a9ea54e8f140f23b1caf1acf3c2fd436c42c7d942",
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
