-- libjxl 0.11.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "jxl", "jxl_threads", "jxl_cms" },
        binaries = { "@PREFIX@/bin" },
    },
}
