-- gflags 2.2.2 -- gcpkg port definition.
-- C++ command-line flags; bottom of the gflags -> glog chain.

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
        "gflags",
      },
      binaries = {},
    },
}
