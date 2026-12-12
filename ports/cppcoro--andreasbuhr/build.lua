-- cppcoro--andreasbuhr 0.0.2024-8642e98 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            BUILD_TESTING = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cppcoro" },
        link_flags = { "-lpthread" },
    },
}
