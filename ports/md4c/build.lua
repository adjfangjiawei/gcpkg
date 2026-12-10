-- md4c 0.5.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "md4c",
    version = "0.5.2",
    license = "MIT",
    homepage = "https://github.com/mity/md4c",
    description = "Fast, SAX-like C Markdown parser compliant with CommonMark",
    source = {
        url = "https://codeload.github.com/mity/md4c/tar.gz/refs/tags/release-0.5.2",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "md4c-html", "md4c" },
        binaries = {},
    },
}
