-- angelscript 2.37.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { source = "angelscript/projects/cmake", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "angelscript" },
        binaries = {},
    },
}
