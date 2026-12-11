-- cppcoro--andreasbuhr 0.0.2024-8642e98 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "cppcoro--andreasbuhr",
    version = "0.0.2024-8642e98",
    license = "MIT",
    homepage = "https://github.com/andreasbuhr/cppcoro",
    description = "C++20 coroutine abstractions library (maintained CMake fork of lewissbaker/cppcoro)",

    source = {
        url = "https://codeload.github.com/andreasbuhr/cppcoro/tar.gz/8642e98596a9",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = {
            BUILD_TESTING = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cppcoro" },
        link_flags = { "-lpthread" },
    },
}
