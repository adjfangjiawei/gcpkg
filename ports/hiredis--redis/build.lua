-- hiredis 1.2.0 -- gcpkg port definition.
-- Redis C client; tests/SSL disabled.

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
        "hiredis",
      },
      binaries = {},
    },
}
