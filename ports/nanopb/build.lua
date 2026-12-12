-- nanopb 0.4.9.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/nanopb" },
        libdirs = { "@LIBDIR@" },
        libs = { "protobuf-nanopb" },
        binaries = {},
    },
}
