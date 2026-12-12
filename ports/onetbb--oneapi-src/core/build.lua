-- tbb-core 2022.0.0 -- atomic onetbb-suite tbb component port.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    cmake = {
        generator = "Ninja",
        defines = {
            TBB_BUILD = "ON",
            TBBMALLOC_BUILD = "OFF",
            TBBMALLOC_PROXY_BUILD = "OFF",
        },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "tbb" }, binaries = {} },
}
