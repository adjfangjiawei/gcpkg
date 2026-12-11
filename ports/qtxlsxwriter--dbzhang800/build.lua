-- qtxlsxwriter--dbzhang800 0.3.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "qtxlsxwriter--dbzhang800",
    version = "0.3.0",
    license = "MIT",
    homepage = "https://github.com/dbzhang800/QtXlsxWriter",
    description = "Qt .xlsx spreadsheet reader and writer library",

    source = {
        url = "https://codeload.github.com/dbzhang800/QtXlsxWriter/tar.gz/refs/tags/v0.3.0",
        strip = 1,
    },
    dependencies = { "qt/base", "zlib--madler" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "QtXlsx" },
    },
}
