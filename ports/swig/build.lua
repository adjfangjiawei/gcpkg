-- swig 4.3.0 -- self-contained build/codegen tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "swig",
    version = "4.3.0",
    license = "GPL-3.0-or-later",
    homepage = "https://www.swig.org",
    description = "Connects C/C++ libraries to Python, Lua, Go, Java, Ruby, and other languages",
    source = {
        url = "https://downloads.sourceforge.net/project/swig/swig/swig-4.3.0/swig-4.3.0.tar.gz",
        strip = 1,
    },
    dependencies = { "pcre2--pcre2project" },
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}
