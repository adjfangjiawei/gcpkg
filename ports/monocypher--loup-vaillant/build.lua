-- monocypher 4.0.2 -- easy-to-use, small, auditable C crypto library.
local recipe = require("gcpkg.recipe")

return recipe.make {
    make = {
        vars = function(ctx)
            return { PREFIX = ctx.prefix }
        end,
        targets = { "library" },
        install_target = "install",
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "monocypher" },
        binaries = {},
    },
}
