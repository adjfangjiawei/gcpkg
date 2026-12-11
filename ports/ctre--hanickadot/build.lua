-- ctre 3.9.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "ctre--hanickadot",
    version = "3.9.0",
    license = "Apache-2.0",
    homepage = "https://github.com/hanickadot/compile-time-regular-expressions",
    description = "Compile-Time Regular Expressions in C++17/20",
    source = {
        url = "https://codeload.github.com/hanickadot/compile-time-regular-expressions/tar.gz/refs/tags/v3.9.0",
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
