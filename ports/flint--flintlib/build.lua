-- flint--flintlib 3.6.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "flint--flintlib",
    version = "3.6.0",
    license = "LGPL-3.0-or-later",
    homepage = "https://flintlib.org",
    description = "FLINT (Fast Library for Number Theory) in C",
    abi_surface = "c",
    source = {
        url = "https://codeload.github.com/flintlib/flint/tar.gz/refs/tags/v3.6.0",
        strip = 1,
    },
    dependencies = { "gmp--gmplib", "mpfr--gnu" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            BUILD_TESTING = "OFF",
            BUILD_DOCS = "OFF",
            WITH_NTL = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "flint" },
        link_flags = { "-lpthread", "-lm" },
    },
}
