-- fastgltf 0.8.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "fastgltf--spnda",
    version = "0.8.0",
    license = "MIT",
    homepage = "https://github.com/spnda/fastgltf",
    description = "Modern C++17 glTF 2.0 parser focused on speed and low memory overhead",
    source = {
        url = "https://codeload.github.com/spnda/fastgltf/tar.gz/refs/tags/v0.8.0",
        strip = 1,
    },
    dependencies = { "simdjson" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "fastgltf" },
        binaries = {},
    },
}
