-- check 0.15.2 -- gcpkg port definition.
-- C unit-test framework; static libcheck only.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "check--libcheck",
    version = "0.15.2",
    license = "LGPL-2.1",
    homepage = "https://libcheck.github.io/check",
    description = "Unit testing framework for C",
    source = {
        url = "https://codeload.github.com/libcheck/check/tar.gz/refs/tags/0.15.2",
        sha256 = "998d355294bb94072f40584272cf4424571c396c631620ce463f6ea97aa67d2e",
        strip = 1,
    },
    dependencies = {},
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
