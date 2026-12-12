-- msdfgen-ext 1.12.1 -- atomic msdfgen FreeType/PNG/SVG extension library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        fs.rm(util.join(ctx.prefix, "lib", "libmsdfgen-core.a"))
        fs.rm(util.join(ctx.prefix, "lib", "libmsdfgen-core.so"))
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "msdfgen-ext" }, binaries = {} },
}
