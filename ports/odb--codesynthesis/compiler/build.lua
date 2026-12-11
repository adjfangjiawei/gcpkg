-- odb--codesynthesis/compiler 2.6.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "odb--codesynthesis/compiler",
    version = "2.6.0",
    license = "GPL-3.0-only",
    homepage = "https://git.codesynthesis.com/cgit/odb/odb/",
    description = "CodeSynthesis ODB C++ ORM compiler plugin (GCC plugin frontend)",
    abi_surface = "tool",
    compiler_policy = "gcc-only",
    source = {
        url = "https://git.codesynthesis.com/cgit/odb/odb/snapshot/odb-v2.6.0.tar.gz",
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
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}
