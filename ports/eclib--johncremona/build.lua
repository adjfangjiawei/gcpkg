-- eclib--johncremona 20261210 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "eclib--johncremona",
    version = "20261210",
    license = "GPL-2.0-or-later",
    homepage = "https://github.com/JohnCremona/eclib",
    description = "John Cremona's eclib (libec) C++ library for elliptic curves over Q and modular symbols",

    source = {
        url = "https://codeload.github.com/JohnCremona/eclib/tar.gz/refs/tags/v20261210",
        strip = 1,
    },
    dependencies = { "ntl--libntl", "flint--flintlib", "gmp--gmplib" },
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
        configure_args = { "--disable-dependency-tracking", "--disable-allprogs" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ec" },
        link_flags = { "-lm" },
    },
}
