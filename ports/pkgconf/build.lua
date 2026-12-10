-- pkgconf 2.3.0 -- self-contained pkg-config replacement built from source.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.autotools {
    name = "pkgconf",
    version = "2.3.0",
    license = "ISC",
    homepage = "https://gitea.treehouse.systems/ariadne/pkgconf",
    description = "Self-contained package compiler and linker metadata toolkit (pkg-config)",
    source = {
        url = "https://distfiles.ariadne.space/pkgconf/pkgconf-2.3.0.tar.xz",
        strip = 1,
    },
    dependencies = {},
    autotools = { args = {} },
    post_install = function(ctx)
        local bindir = ctx.prefix .. "/bin"
        if fs.isfile(bindir .. "/pkgconf") and not fs.isfile(bindir .. "/pkg-config") then
            ctx.exec({ "ln", "-sf", "pkgconf", bindir .. "/pkg-config" }, { cwd = bindir, log = ctx.log })
        end
    end,
    exports = {
        includes = { "@PREFIX@/include/pkgconf" },
        libdirs = { "@LIBDIR@" },
        libs = { "pkgconf" },
        binaries = { "@PREFIX@/bin" },
    },
}
