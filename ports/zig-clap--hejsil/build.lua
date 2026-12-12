-- zig-clap 0.8.0 -- simple command-line argument parsing library for Zig.
local recipe = require("gcpkg.recipe")

return recipe.zig {
    zig = { args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
    },
}
