-- soci 4.0.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "soci",
    version = "4.0.3",
    license = "BSL-1.0",
    homepage = "https://soci.sourceforge.net",
    description = "C++ database access library with backends for SQLite, PostgreSQL, MySQL, and ODBC",
    source = {
        url = "https://codeload.github.com/SOCI/soci/tar.gz/refs/tags/v4.0.3",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "soci_core" },
        binaries = {},
    },
}
