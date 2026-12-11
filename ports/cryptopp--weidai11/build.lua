-- cryptopp 8.9.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "cryptopp--weidai11",
    version = "8.9.0",
    license = "BSL-1.0",
    homepage = "https://www.cryptopp.com",
    description = "Crypto++ free C++ class library of cryptographic schemes",
    source = {
        url = "https://codeload.github.com/weidai11/cryptopp/tar.gz/refs/tags/CRYPTOPP_8_9_0",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local env = util.merge(ctx.env or {}, {
            CXX = ctx.cxx or "clang++",
            AR = ctx.ar or "llvm-ar",
            PREFIX = ctx.prefix,
        })
        ctx.exec({ "make", "-j" .. tostring(ctx.jobs or 4), "static", "PREFIX=" .. ctx.prefix }, { cwd = ctx.src, log = ctx.log, env = env })
        ctx.exec({ "make", "install-lib", "PREFIX=" .. ctx.prefix }, { cwd = ctx.src, log = ctx.log, env = env })
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "cryptopp" },
            link_flags = { "-lpthread" },
        }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cryptopp" },
        link_flags = { "-lpthread" },
    },
}
