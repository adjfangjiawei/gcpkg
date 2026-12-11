-- haskell/ghc 9.12.2 -- Glasgow Haskell Compiler prebuilt toolchain port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local net = require("gcpkg.net")

return recipe.define {
    name = "haskell/ghc",
    version = "9.12.2",
    license = "BSD-3-Clause",
    homepage = "https://www.haskell.org/ghc/",
    description = "Glasgow Haskell Compiler (GHC) standalone toolchain",
    abi_surface = "tool",
    dependencies = {},
    build = function(ctx)
        local ver = ctx.version or "9.12.2"
        local arch = (ctx.arch == "aarch64" or ctx.arch == "arm64") and "aarch64" or "x86_64"
        local url = string.format("https://downloads.haskell.org/~ghc/%s/ghc-%s-%s-deb12-linux.tar.xz", ver, ver, arch)
        local dst = util.join(ctx.build_dir, "ghc-bindist")
        net.prepare({ url = url, strip = 1 }, dst, {
            cache_dir = util.join(ctx.store.root, "cache"),
            log = ctx.log,
        })
        fs.mkdirs(ctx.prefix)
        ctx.exec({ "./configure", "--prefix=" .. ctx.prefix }, { cwd = dst, log = ctx.log, env = ctx.env })
        ctx.exec({ "make", "install" }, { cwd = dst, log = ctx.log, env = ctx.env })
        return {
            includes = {},
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = {},
            binaries = { util.join(ctx.prefix, "bin") },
        }
    end,
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}
