-- unity-test 2.6.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "unity-test",
    version = "2.6.1",
    license = "MIT",
    homepage = "https://www.throwtheswitch.org/unity",
    description = "Simple unit testing framework for C (especially embedded C)",
    source = {
        url = "https://codeload.github.com/ThrowTheSwitch/Unity/tar.gz/refs/tags/v2.6.1",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "unity" },
        binaries = {},
    },
}
