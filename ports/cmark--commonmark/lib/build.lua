-- libcmark 0.31.1 -- atomic CommonMark C parsing & rendering library (no CLI executable).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        fs.rm(util.join(ctx.prefix, "bin"))
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cmark" },
        binaries = {},
    },
}
