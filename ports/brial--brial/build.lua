-- brial--brial 1.2.15 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "brial--brial",
    version = "1.2.15",
    license = "GPL-2.0-or-later",
    homepage = "https://github.com/BRiAl/BRiAl",
    description = "BRiAl (Boolean Ring Algebra / PolyBoRi) C++ library for polynomials over Boolean rings",

    source = {
        url = "https://codeload.github.com/BRiAl/BRiAl/tar.gz/refs/tags/1.2.15",
        strip = 1,
    },
    dependencies = { "boost--boostorg" },
    pre_configure = function(ctx)
        local fs = require("gcpkg.fs")
        if not fs.isfile(ctx.src .. "/configure") then
            if fs.isfile(ctx.src .. "/autogen.sh") then
                ctx.exec({ "sh", "autogen.sh" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
            else
                ctx.exec({ "autoreconf", "-fi" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
            end
        end
    end,
    autotools = {
        configure_args = { "--disable-dependency-tracking" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "brial_groebner", "brial" },
    },
}
