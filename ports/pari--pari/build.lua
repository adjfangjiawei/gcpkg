-- pari 2.19.1 -- PARI/GP computer algebra system and C number theory library.
local recipe = require("gcpkg.recipe")
local util = require("gcpkg.util")

return recipe.define {
    name = "pari--pari",
    version = "2.19.1",
    license = "GPL-2.0-or-later",
    homepage = "https://pari.math.u-bordeaux.fr",
    description = "PARI/GP fast computer algebra system for number theory (libpari + gp CLI)",
    abi_surface = "c",
    source = {
        url = "https://pari.math.u-bordeaux.fr/pub/pari/unix/pari-2.19.1.tar.gz",
        strip = 1,
    },
    dependencies = { "gmp--gmplib" },
    build = function(ctx)
        local gmp = ctx.dep("gmp--gmplib")
        ctx.exec({
            "./Configure",
            "--prefix=" .. ctx.prefix,
            "--with-gmp=" .. gmp.prefix,
            "--mt=pthread",
        }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        ctx.exec({ "make", "-j" .. tostring(ctx.jobs or 4), "gp", "lib-sta" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        ctx.exec({ "make", "install", "install-lib-sta" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "pari" },
            binaries = { util.join(ctx.prefix, "bin") },
            link_flags = { "-lpthread", "-ldl", "-lm" },
        }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "pari" },
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lpthread", "-ldl", "-lm" },
    },
}
