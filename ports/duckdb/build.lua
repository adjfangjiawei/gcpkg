-- DuckDB 1.2.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "duckdb",
    version = "1.2.1",
    license = "MIT",
    homepage = "https://duckdb.org",
    description = "In-process analytical SQL database management system (OLAP)",
    source = {
        url = "https://codeload.github.com/duckdb/duckdb/tar.gz/refs/tags/v1.2.1",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "duckdb" },
        binaries = { "@PREFIX@/bin" },
    },
}
