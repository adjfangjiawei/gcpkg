-- redis-plus-plus 1.3.14 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "redis-plus-plus",
    version = "1.3.14",
    license = "Apache-2.0",
    homepage = "https://github.com/sewenew/redis-plus-plus",
    description = "Modern C++ client for Redis built on top of hiredis",
    source = {
        url = "https://codeload.github.com/sewenew/redis-plus-plus/tar.gz/refs/tags/1.3.14",
        strip = 1,
    },
    dependencies = { "hiredis" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "redis++" },
        binaries = {},
    },
}
