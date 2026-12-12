-- bdwgc--ivmai/cord 8.2.12 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            build_tests = "OFF",
            enable_docs = "OFF",
            build_cord = "ON",
            enable_threads = "ON",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cord", "gc" },
        link_flags = { "-lpthread", "-ldl" },
    },
}
