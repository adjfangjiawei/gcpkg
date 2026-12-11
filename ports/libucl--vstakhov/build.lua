-- libucl 0.9.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libucl--vstakhov",
    version = "0.9.2",
    license = "BSD-2-Clause",
    homepage = "https://github.com/vstakhov/libucl",
    description = "Universal Configuration Library parser (JSON/nginx/UCL superset)",
    source = {
        url = "https://codeload.github.com/vstakhov/libucl/tar.gz/refs/tags/0.9.2",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ucl" },
        binaries = {},
    },
}
