-- ftpclient-cpp--embeddedmz 2.0.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "ftpclient-cpp--embeddedmz",
    version = "2.0.0",
    license = "MIT",
    homepage = "https://github.com/embeddedmz/ftpclient-cpp",
    description = "C++ wrapper around libcurl for FTP/FTPS file transfers",

    source = {
        url = "https://codeload.github.com/embeddedmz/ftpclient-cpp/tar.gz/refs/tags/v2.0.0",
        strip = 1,
    },
    dependencies = { "curl" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ftpclient" },
    },
}
