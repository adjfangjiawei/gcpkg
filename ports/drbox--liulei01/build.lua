-- drbox--liulei01 0.0.2019-b5c76e0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            BUILD_python = "OFF",
            BUILD_docs = "OFF",
            CPU_ONLY = "ON",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "caffe" },
        binaries = { "@PREFIX@/bin" },
    },
}
