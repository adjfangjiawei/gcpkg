-- zig-clap 0.8.0 -- simple command-line argument parsing library for Zig.
local recipe = require("gcpkg.recipe")

return recipe.zig {
    name = "zig-clap--hejsil",
    version = "0.8.0",
    license = "MIT",
    homepage = "https://github.com/Hejsil/zig-clap",
    description = "Simple and easy-to-use command line argument parser library for Zig",
    source = {
        url = "https://codeload.github.com/Hejsil/zig-clap/tar.gz/refs/tags/0.8.0",
        strip = 1,
    },
    dependencies = { "zig--ziglang" },
    zig = { args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
    },
}
