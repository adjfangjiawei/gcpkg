-- cmark 0.31.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "cmark",
    version = "0.31.1",
    license = "BSD-2-Clause",
    homepage = "https://commonmark.org",
    description = "CommonMark reference Markdown parsing and rendering C library",
    source = {
        url = "https://codeload.github.com/commonmark/cmark/tar.gz/refs/tags/0.31.1",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cmark" },
        binaries = {},
    },
}
