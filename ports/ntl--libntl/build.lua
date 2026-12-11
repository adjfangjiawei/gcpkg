-- ntl 11.6.0 -- Shoup's Number Theory Library (NTL).
local recipe = require("gcpkg.recipe")
local util = require("gcpkg.util")

return recipe.define {
    name = "ntl--libntl",
    version = "11.6.0",
    license = "LGPL-2.1-or-later",
    homepage = "https://libntl.org",
    description = "Victor Shoup's Number Theory Library (NTL) for C++",
    source = {
        url = "https://codeload.github.com/libntl/ntl/tar.gz/refs/tags/v11.6.0",
        strip = 1,
    },
    dependencies = { "gmp--gmplib" },
    build = function(ctx)
        local gmp = ctx.dep("gmp--gmplib")
        local srcDir = util.join(ctx.src, "src")
        local cfg = {
            "./configure",
            "PREFIX=" .. ctx.prefix,
            "CXX=" .. (ctx.cxx or "clang++"),
            "NTL_GMP_LIP=on",
            "GMP_PREFIX=" .. gmp.prefix,
            "NATIVE=off",
            "NTL_THREADS=on",
            "SHARED=off",
        }
        ctx.exec(cfg, { cwd = srcDir, log = ctx.log, env = ctx.env })
        ctx.exec({ "make", "-j" .. tostring(ctx.jobs or 4) }, { cwd = srcDir, log = ctx.log, env = ctx.env })
        ctx.exec({ "make", "install" }, { cwd = srcDir, log = ctx.log, env = ctx.env })
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "ntl" },
            link_flags = { "-lpthread", "-lm" },
        }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ntl" },
        link_flags = { "-lpthread", "-lm" },
    },
}
