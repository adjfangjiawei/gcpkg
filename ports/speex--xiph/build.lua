-- Speex 1.2.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "speex--xiph",
    version = "1.2.1",
    license = "BSD-3-Clause",
    homepage = "https://www.speex.org",
    description = "Patent-free speech audio compression format and library",
    source = {
        url = "https://downloads.xiph.org/releases/speex/speex-1.2.1.tar.gz",
        strip = 1,
    },
    dependencies = {},
    autotools = { args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "speex" },
        binaries = { "@PREFIX@/bin" },
    },
}
