-- fast-float 8.0.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "fast-float--fastfloat",
    version = "8.0.2",
    license = "Apache-2.0 OR MIT",
    homepage = "https://github.com/fastfloat/fast_float",
    description = "Fast and exact implementation of C++ from_chars for float/double",
    source = {
        url = "https://codeload.github.com/fastfloat/fast_float/tar.gz/refs/tags/v8.0.2",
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
