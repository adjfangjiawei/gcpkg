-- mash--marbl 2.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "mash--marbl",
    version = "2.3",
    license = "BSD-3-Clause",
    homepage = "https://github.com/marbl/Mash",
    description = "Fast genome and metagenome distance estimation using MinHash (C++)",

    source = {
        url = "https://codeload.github.com/marbl/Mash/tar.gz/refs/tags/v2.3",
        strip = 1,
    },
    dependencies = { "capnproto", "gsl--gnu", "zlib--madler" },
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
        libs = { "mash" },
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lpthread", "-lm" },
    },
}
