-- hidapi 0.15.0 -- gcpkg port definition.
-- HID device access; CMake over libusb. Static build avoids linking the non-PIC libusb-1.0.a into a .so.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            Iconv_IS_BUILT_IN = "TRUE",
            Iconv_INCLUDE_DIR = "/usr/include",
        },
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
        "hidapi-libusb",
        "hidapi-hidraw",
      },
      binaries = {},
    },
}
