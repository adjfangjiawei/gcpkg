-- check 0.15.2 -- gcpkg port definition.
-- C unit-test framework; static libcheck only.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            HAVE_STRUCT_ITIMERSPEC_IT_VALUE = "1",
            HAVE_CLOCKID_T = "1",
            CLOCKID_T = "4",
            HAVE_TIMER_T = "1",
            TIMER_T = "8",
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
        "check",
      },
      binaries = {},
    },
}
