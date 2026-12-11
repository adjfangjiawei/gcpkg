-- mariadb-connector-c 3.4.4 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "mariadb-connector-c--mariadb-corporation",
    version = "3.4.4",
    license = "LGPL-2.1",
    homepage = "https://mariadb.org",
    description = "MariaDB and MySQL C client library",
    source = {
        url = "https://codeload.github.com/mariadb-corporation/mariadb-connector-c/tar.gz/refs/tags/v3.4.4",
        strip = 1,
    },
    dependencies = { "zlib--madler", "openssl", "zstd--facebook" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "mariadb" },
        binaries = {},
    },
}
