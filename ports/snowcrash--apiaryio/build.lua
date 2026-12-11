-- snowcrash--apiaryio 1.0.10 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "snowcrash--apiaryio",
    version = "1.0.10",
    license = "MIT",
    homepage = "https://github.com/apiaryio/snowcrash",
    description = "API Blueprint C++ parser and CLI tool",

    source = {
        url = "https://codeload.github.com/apiaryio/snowcrash/tar.gz/refs/tags/v1.0.10",
        strip = 1,
    },
    dependencies = {},

    autotools = {
        configure_args = { "--disable-dependency-tracking" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "snowcrash" },
        binaries = { "@PREFIX@/bin" },
    },
}
