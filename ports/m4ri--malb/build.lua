-- m4ri 20240729 -- Method of the Four Russians Inversion over GF(2) (pure C, Clang static).
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "m4ri--malb",
    version = "20240729",
    license = "GPL-2.0-or-later",
    homepage = "https://bitbucket.org/malb/m4ri",
    description = "M4RI library for fast arithmetic with dense matrices over F_2",
    abi_surface = "c",
    source = {
        url = "https://codeload.github.com/malb/m4ri/tar.gz/refs/tags/release-20240729",
        strip = 1,
    },
    dependencies = {},
    pre_configure = function(ctx)
        local fs = require("gcpkg.fs")
        if not fs.isfile(ctx.src .. "/configure") then
            ctx.exec({ "autoreconf", "-fi" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        end
    end,
    autotools = {
        configure_args = { "--disable-dependency-tracking", "--disable-openmp" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "m4ri" },
        link_flags = { "-lm" },
    },
}
