-- frozen 1.2.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "frozen--serge-sans-paille",
    version = "1.2.0",
    license = "Apache-2.0",
    homepage = "https://github.com/serge-sans-paille/frozen",
    description = "Header-only constexpr alternative to gperf for C++14 users",
    source = {
        url = "https://codeload.github.com/serge-sans-paille/frozen/tar.gz/refs/tags/1.2.0",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {  },
        binaries = {},
    },
}
