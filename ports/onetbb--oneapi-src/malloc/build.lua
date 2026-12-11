-- tbb-malloc 2022.0.0 -- atomic onetbb-suite tbbmalloc component port.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "onetbb--oneapi-src/malloc", version = "2022.0.0", license = "Apache-2.0",
    homepage = "https://oneapi-src.github.io/oneTBB/",
    description = "oneTBB atomic scalable concurrent memory allocator library (zero task-scheduler bloat)",
    source = { url = "https://codeload.github.com/oneapi-src/oneTBB/tar.gz/refs/tags/v2022.0.0", strip = 1 },
    dependencies = {},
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
