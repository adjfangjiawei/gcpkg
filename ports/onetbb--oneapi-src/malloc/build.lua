-- tbb-malloc 2022.0.0 -- atomic onetbb-suite tbbmalloc component port.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    cmake = {
        generator = "Ninja",
        defines = {
            TBB_BUILD = "OFF",
            TBBMALLOC_BUILD = "ON",
            TBBMALLOC_PROXY_BUILD = "OFF",
        },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "tbbmalloc" }, binaries = {} },
}
