-- qdldl 0.1.9 -- gcpkg atomic port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "qdldl--osqp",
    version = "0.1.9",
    license = "Apache-2.0",
    homepage = "https://github.com/osqp/qdldl",
    description = "Free LDL factorisation routine for quasi-definite linear systems",
    source = {
        url = "https://codeload.github.com/osqp/qdldl/tar.gz/refs/tags/v0.1.9",
        strip = 1,
    },
    dependencies = {},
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
