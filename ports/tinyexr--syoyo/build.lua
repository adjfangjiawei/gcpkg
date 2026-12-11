-- tinyexr 1.0.9 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "tinyexr--syoyo",
    version = "1.0.9",
    license = "BSD-3-Clause",
    homepage = "https://github.com/syoyo/tinyexr",
    description = "Tiny OpenEXR image loader/saver library in C++",
    source = {
        url = "https://codeload.github.com/syoyo/tinyexr/tar.gz/refs/tags/v1.0.9",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "tinyexr.h" }, { src = "deps/miniz/miniz.h" } },
        include = "tinyexr.h",
        cxx = true,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
