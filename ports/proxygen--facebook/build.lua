-- proxygen 2026.10.26.00 -- gcpkg port definition.
-- Top of the Facebook stack: folly -> fizz -> wangle/mvfst -> proxygen (plus cmake and the L0 crypto/compression chain).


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
        "proxygen",
      },
      binaries = {},
    },
}
