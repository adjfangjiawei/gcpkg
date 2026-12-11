-- givaro--linbox-team 4.2.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "givaro--linbox-team",
    version = "4.2.2",
    license = "CECILL-B",
    homepage = "https://github.com/linbox-team/givaro",
    description = "Givaro C++ library for arithmetic and algebraic computations (finite fields, polynomials)",

    source = {
        url = "https://codeload.github.com/linbox-team/givaro/tar.gz/refs/tags/v4.2.2",
        strip = 1,
    },
    dependencies = { "gmp--gmplib" },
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
        libs = { "givaro" },
        link_flags = { "-lm" },
    },
}
