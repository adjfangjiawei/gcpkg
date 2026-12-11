-- libpkgconf 2.3.0 -- atomic pkgconf C library ONLY (Meson build; CLI in pkgconf-cli).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.meson {
    name = "pkgconf/libpkgconf",
    version = "2.3.0",
    license = "ISC",
    homepage = "https://gitea.treehouse.systems/ariadne/pkgconf",
    description = "Self-contained package compiler and linker metadata C library (atomic libpkgconf)",
    source = {
        url = "https://distfiles.ariadne.space/pkgconf/pkgconf-2.3.0.tar.xz",
        strip = 1,
    },
    dependencies = {},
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
