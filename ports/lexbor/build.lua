-- lexbor 2.4.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    post_install = function(ctx)
        local fs = require("gcpkg.fs")
        local st = ctx.prefix .. "/lib/liblexbor_static.a"
        local dst = ctx.prefix .. "/lib/liblexbor.a"
        if fs.isfile(st) and not fs.isfile(dst) then
            ctx.exec({ "ln", "-sf", "liblexbor_static.a", dst }, { log = ctx.log })
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lexbor" },
        binaries = {},
    },
}
