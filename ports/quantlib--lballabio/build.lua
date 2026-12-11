-- quantlib--lballabio 1.44 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "quantlib--lballabio",
    version = "1.44",
    license = "BSD-3-Clause",
    homepage = "https://www.quantlib.org",
    description = "QuantLib quantitative finance C++ library",

    source = {
        url = "https://codeload.github.com/lballabio/QuantLib/tar.gz/refs/tags/v1.44",
        strip = 1,
    },
    dependencies = { "boost--boostorg" },
    cmake = {
        defines = {
            QL_BUILD_BENCHMARK = "OFF",
            QL_BUILD_EXAMPLES = "OFF",
            QL_BUILD_TEST_SUITE = "OFF",
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "QuantLib" },
        link_flags = { "-lpthread", "-lm" },
    },
}
