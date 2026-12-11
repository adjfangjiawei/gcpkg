-- odb--codesynthesis/libodb 2.5.0-b.25 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "odb--codesynthesis/libodb",
    version = "2.5.0-b.25",
    license = "GPL-2.0-only",
    homepage = "https://git.codesynthesis.com/cgit/odb/libodb/",
    description = "CodeSynthesis ODB common C++ ORM runtime library (libodb)",

    source = {
        url = "https://git.codesynthesis.com/cgit/odb/libodb/snapshot/libodb-v2.5.0-b.25.tar.gz",
        strip = 1,
    },
    dependencies = {},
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
        libs = { "odb" },
        link_flags = { "-lpthread" },
    },
}
