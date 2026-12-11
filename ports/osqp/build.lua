-- osqp 1.0.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "osqp",
    version = "1.0.0",
    license = "Apache-2.0",
    homepage = "https://osqp.org",
    description = "Operator Splitting Quadratic Program (QP) convex optimization solver",
    source = {
        url = "https://codeload.github.com/osqp/osqp/tar.gz/refs/tags/v1.0.0",
        strip = 1,
    },
    dependencies = { "qdldl--osqp" },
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
