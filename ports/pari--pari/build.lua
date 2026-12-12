-- pari 2.19.1 -- PARI/GP computer algebra system and C number theory library.
local recipe = require("gcpkg.recipe")
local util = require("gcpkg.util")

return recipe.define {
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
