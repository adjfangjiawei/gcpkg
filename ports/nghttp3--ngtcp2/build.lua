-- nghttp3 1.11.0 -- gcpkg port definition.
-- HTTP/3 library; library-only CMake build.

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
        "nghttp3",
      },
      binaries = {},
    },
}
