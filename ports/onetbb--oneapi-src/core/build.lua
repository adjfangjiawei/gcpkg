-- tbb-core 2022.0.0 -- atomic onetbb-suite tbb component port.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "onetbb--oneapi-src/core", version = "2022.0.0", license = "Apache-2.0",
    homepage = "https://oneapi-src.github.io/oneTBB/",
    description = "oneTBB atomic parallel algorithms, task_arena, and concurrent containers library",
    source = { url = "https://codeload.github.com/oneapi-src/oneTBB/tar.gz/refs/tags/v2022.0.0", strip = 1 },
    dependencies = {},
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
