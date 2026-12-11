-- singular--singular 4.4.1p5 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "singular--singular",
    version = "4.4.1p5",
    license = "GPL-2.0-or-later",
    homepage = "https://www.singular.uni-kl.de",
    description = "Singular computer algebra system & libSingular C/C++ library for polynomial computations",

    source = {
        url = "https://codeload.github.com/Singular/Singular/tar.gz/refs/tags/Release-4-4-1p5",
        strip = 1,
    },
    dependencies = { "gmp--gmplib", "mpfr--gnu", "flint--flintlib", "ntl--libntl" },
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
        configure_args = { "--disable-dependency-tracking", "--disable-doc-build", "--without-python" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "Singular", "polys", "factory", "omalloc", "singular_resources" },
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lpthread", "-ldl", "-lm" },
    },
}
