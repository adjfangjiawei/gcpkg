-- tree-sitter 0.25.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.make {
    make = {
        vars = function(ctx)
            return {
                PREFIX = ctx.prefix,
                LIBDIR = ctx.prefix .. "/lib",
                INCLUDEDIR = ctx.prefix .. "/include",
            }
        end,
        targets = function(ctx)
            local link = ctx.linkage and ctx.linkage() or "static"
            if link == "shared" then return { "libtree-sitter.so" } end
            return { "libtree-sitter.a" }
        end,
        install_target = "install",
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "tree-sitter" },
        binaries = {},
    },
}
