-- linenoise master -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "linenoise--antirez",
    version = "master",
    license = "BSD-2-Clause",
    homepage = "https://github.com/antirez/linenoise",
    description = "Minimal zero-config BSD-licensed readline replacement in C",
    source = {
        url = "https://codeload.github.com/antirez/linenoise/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "linenoise.h" }, { src = "linenoise.c" } },
        include = "linenoise.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
