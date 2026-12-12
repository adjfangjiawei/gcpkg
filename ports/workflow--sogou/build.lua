-- workflow--sogou 1.1.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            KAFKA = "n",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "workflow" },
        link_flags = { "-lpthread", "-ldl" },
    },
}
