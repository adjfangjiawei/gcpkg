-- oneapi/math 0.9 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "oneapi/math",
    version = "0.9",
    license = "Apache-2.0",
    homepage = "https://github.com/uxlfoundation/oneMath",
    description = "UXL Foundation oneMath (formerly oneMKL Interfaces) C++ math specification",

    source = {
        url = "https://codeload.github.com/uxlfoundation/oneMath/tar.gz/refs/tags/v0.9",
        strip = 1,
    },
    dependencies = { "openblas--openmathlib" },
    cmake = {
        defines = {
            BUILD_FUNCTIONAL_TESTS = "OFF",
            BUILD_EXAMPLES = "OFF",
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "onemath" },
    },
}
