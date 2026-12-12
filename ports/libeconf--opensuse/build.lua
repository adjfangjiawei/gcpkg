-- libeconf 0.7.5 -- gcpkg port definition.
-- openSUSE /etc config file parser; CMake.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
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
        "econf",
      },
      link_flags = { "-Wl,-rpath,@LIBDIR@" },
      binaries = { "@PREFIX@/bin" },
    },
}
