-- iniparser 4.2.6 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "iniparser--ndevilla",
    version = "4.2.6",
    license = "MIT",
    homepage = "https://gitlab.com/iniparser/iniparser",
    description = "Standalone C library offering parsing of INI files",
    source = {
        url = "https://codeload.github.com/ndevilla/iniparser/tar.gz/refs/tags/v4.2.6",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/iniparser" },
        libdirs = { "@LIBDIR@" },
        libs = { "iniparser" },
        binaries = {},
    },
}
