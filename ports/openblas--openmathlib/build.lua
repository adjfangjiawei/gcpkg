-- OpenBLAS 0.3.29 -- official Makefile build (avoids experimental CMake try_compile getarch).
local recipe = require("gcpkg.recipe")

return recipe.make {
    make = {
        vars = function(ctx)
            local link = ctx.linkage and ctx.linkage() or "static"
            local v = {
                PREFIX = ctx.prefix,
                HOSTCC = ctx.compiler.cc or "cc",
            }
            if link == "static" then
                v.NO_SHARED = "1"
            else
                v.NO_STATIC = "1"
            end
            return v
        end,
        targets = { "libs" },
        install_target = "install",
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "openblas", "pthread", "m" },
        binaries = {},
    },
}
