-- fflas-ffpack--linbox-team 2.5.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "fflas-ffpack--linbox-team",
    version = "2.5.0",
    license = "LGPL-2.1-or-later",
    homepage = "https://github.com/linbox-team/fflas-ffpack",
    description = "FFLAS-FFPACK Finite Field Linear Algebra Subroutines and Package",

    source = {
        url = "https://codeload.github.com/linbox-team/fflas-ffpack/tar.gz/refs/tags/v2.5.0",
        strip = 1,
    },
    dependencies = { "gmp--gmplib", "givaro--linbox-team", "openblas--openmathlib" },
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
        configure_args = { "--disable-dependency-tracking", "--without-archnative" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        link_flags = { "-lm" },
    },
}
