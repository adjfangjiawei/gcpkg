-- Pure build procedure for pkgconf/libpkgconf (all static metadata in features.yaml).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.meson {
    meson = { options = {}, args = {} },
    post_install = function(ctx)
        local bindir = util.join(ctx.prefix, "bin")
        if fs.isdir(bindir) then fs.rm(bindir) end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/pkgconf" },
        libdirs = { "@LIBDIR@" },
        libs = { "pkgconf" },
        binaries = {},
    },
}
