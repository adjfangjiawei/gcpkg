-- liblzfse 1.0 -- atomic Apple LZFSE compression C library ONLY.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    cmake = { defines = {}, args = {} },
    post_install = function(ctx)
        local bindir = util.join(ctx.prefix, "bin")
        if fs.isdir(bindir) then fs.rm(bindir) end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lzfse" },
        binaries = {},
    },
}
