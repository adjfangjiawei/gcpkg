-- trompeloeil 49 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "trompeloeil--rollbear",
    version = "49",
    license = "BSL-1.0",
    homepage = "https://github.com/rollbear/trompeloeil",
    description = "Header-only C++14 mocking framework",
    source = {
        url = "https://codeload.github.com/rollbear/trompeloeil/tar.gz/refs/tags/v49",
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
