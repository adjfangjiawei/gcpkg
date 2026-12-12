-- fizz 2026.10.26.00 -- gcpkg port definition.
-- Facebook v2026.10.26.00 release line, same tag as folly/wangle/mvfst/proxygen.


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
        "fizz",
      },
      binaries = {},
    },
}
