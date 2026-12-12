-- Pure build procedure for pkgconf/libpkgconf (all static metadata in features.yaml).
-- Uses bootstrap autotools (L0 cold-start) so pkgconf has ZERO dependency cycle
-- with systems/meson or systems/cmake.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.autotools {
    autotools = { args = {} },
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
