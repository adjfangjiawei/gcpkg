-- oneapi/dal 2026.3.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "oneapi/dal",
    version = "2026.3.0",
    license = "Apache-2.0",
    homepage = "https://github.com/oneapi-src/oneDAL",
    description = "oneAPI Data Analytics Library (oneDAL)",

    source = {
        url = "https://codeload.github.com/oneapi-src/oneDAL/tar.gz/refs/tags/2026.3.0",
        strip = 1,
    },
    dependencies = { "onetbb--oneapi-src" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "onedal" },
    },
}
