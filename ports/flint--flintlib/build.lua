-- flint--flintlib 3.6.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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
