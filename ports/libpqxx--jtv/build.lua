-- libpqxx 7.10.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libpqxx--jtv",
    version = "7.10.0",
    license = "BSD-3-Clause",
    homepage = "https://pqxx.org/development/libpqxx/",
    description = "Official C++ client API for PostgreSQL",
    source = {
        url = "https://codeload.github.com/jtv/libpqxx/tar.gz/refs/tags/7.10.0",
        strip = 1,
    },
    dependencies = { "libpq--postgresql" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "pqxx" },
        binaries = {},
    },
}
