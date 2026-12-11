-- Tracy Profiler 0.11.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "tracy--wolfpld",
    version = "0.11.1",
    license = "BSD-3-Clause",
    homepage = "https://github.com/wolfpld/tracy",
    description = "Real-time nanosecond resolution frame and sampling profiler client library",
    source = {
        url = "https://codeload.github.com/wolfpld/tracy/tar.gz/refs/tags/v0.11.1",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "TracyClient" },
        binaries = {},
    },
}
