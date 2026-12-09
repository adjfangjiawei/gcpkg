-- tree-sitter 0.25.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.make {
    name = "tree-sitter",
    version = "0.25.2",
    license = "MIT",
    homepage = "https://tree-sitter.github.io",
    description = "Incremental parsing system and C runtime library for programming tools",
    source = {
        url = "https://codeload.github.com/tree-sitter/tree-sitter/tar.gz/refs/tags/v0.25.2",
        strip = 1,
    },
    dependencies = {},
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
