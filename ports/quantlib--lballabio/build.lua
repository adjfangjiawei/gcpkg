-- quantlib--lballabio 1.44 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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
