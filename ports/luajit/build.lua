-- luajit 2.1 -- Just-In-Time compiler for Lua built from source.
local recipe = require("gcpkg.recipe")

return recipe.make {
    make = {
        vars = function(ctx)
            local link = ctx.linkage and ctx.linkage() or "static"
            return {
                PREFIX = ctx.prefix,
                BUILDMODE = (link == "shared") and "dynamic" or "static",
            }
        end,
        targets = { "amalg" },
        install_target = "install",
    },
    exports = {
        includes = { "@PREFIX@/include/luajit-2.1" },
        libdirs = { "@LIBDIR@" },
        libs = { "luajit-5.1" },
        binaries = { "@PREFIX@/bin" },
    },
}
