-- qdldl 0.1.9 -- gcpkg atomic port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    cmake = { defines = {} },
    post_install = function(ctx)
        -- Also install clean source tree so downstream FetchContent consumers
        -- (such as osqp) can consume qdldl completely offline via
        -- FETCHCONTENT_SOURCE_DIR_QDLDL.
        local srcDst = util.join(ctx.prefix, "share", "qdldl-src")
        fs.mkdirs(srcDst)
        ctx.exec({ "cp", "-a", ctx.src .. "/.", srcDst }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/qdldl" },
        libdirs = { "@LIBDIR@" },
        libs = { "qdldl" },
        binaries = {},
    },
}
