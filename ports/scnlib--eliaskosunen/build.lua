-- scnlib 4.0.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "scnlib--eliaskosunen",
    version = "4.0.1",
    license = "Apache-2.0",
    homepage = "https://scnlib.dev",
    description = "Modern C++ library for replacing scanf and std::istream",
    source = {
        url = "https://codeload.github.com/eliaskosunen/scnlib/tar.gz/refs/tags/v4.0.1",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "scn" },
        binaries = {},
    },
}
