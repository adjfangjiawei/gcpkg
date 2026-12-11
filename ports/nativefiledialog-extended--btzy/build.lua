-- nativefiledialog-extended 1.2.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "nativefiledialog-extended--btzy",
    version = "1.2.1",
    license = "Zlib",
    homepage = "https://github.com/btzy/nativefiledialog-extended",
    description = "Small C library that portably invokes native file open, folder select, and save dialogs",
    source = {
        url = "https://codeload.github.com/btzy/nativefiledialog-extended/tar.gz/refs/tags/v1.2.1",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "nfd" },
        binaries = {},
    },
}
