-- idgenerator--yitter 1.3.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "idgenerator--yitter",
    version = "1.3.3",
    license = "MIT",
    homepage = "https://github.com/yitter/IdGenerator",
    description = "High-performance Snowflake Drift distributed ID generator (C/C++ core)",
    abi_surface = "c",
    source = {
        url = "https://codeload.github.com/yitter/IdGenerator/tar.gz/refs/tags/v1.3.3",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        source = "C/source",
        defines = {
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "yitidgengo" },
    },
}
