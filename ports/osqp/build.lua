-- osqp 1.0.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
local util = require("gcpkg.util")

return recipe.cmake {
    cmake = {
        defines = function(ctx)
            local qdldl = ctx.dep("qdldl")
            if qdldl and qdldl.prefix then
                return {
                    FETCHCONTENT_SOURCE_DIR_QDLDL = util.join(qdldl.prefix, "share", "qdldl-src"),
                }
            end
            return {}
        end,
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/osqp" },
        libdirs = { "@LIBDIR@" },
        libs = { "osqpstatic" },
        binaries = {},
    },
}
