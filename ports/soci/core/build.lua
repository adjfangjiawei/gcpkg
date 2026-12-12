-- soci-core 4.0.3 -- atomic SOCI core library (without database backends).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            SOCI_TESTS = "OFF",
            SOCI_EMPTY = "OFF",
            SOCI_DB2 = "OFF",
            SOCI_FIREBIRD = "OFF",
            SOCI_MYSQL = "OFF",
            SOCI_ODBC = "OFF",
            SOCI_ORACLE = "OFF",
            SOCI_POSTGRESQL = "OFF",
            SOCI_SQLITE3 = "OFF",
            WITH_BOOST = "OFF",
            WITH_DB2 = "OFF",
            WITH_FIREBIRD = "OFF",
            WITH_MYSQL = "OFF",
            WITH_ODBC = "OFF",
            WITH_ORACLE = "OFF",
            WITH_POSTGRESQL = "OFF",
            WITH_SQLITE3 = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "soci_core" },
        binaries = {},
    },
}
