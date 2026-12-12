-- ippicv -- Intel IPPICV (OpenCV 3rdparty prebuilt SIMD vision primitives).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    build = function(ctx)
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir); fs.mkdirs(libdir)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", incdir }, { log = ctx.log })
        ctx.exec({ "cp", "-a", util.join(ctx.src, "lib", "intel64") .. "/.", libdir }, { log = ctx.log })
        return { includes = { incdir }, libdirs = { libdir }, libs = { "ippicv" } }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ippicv" },
    },
}
