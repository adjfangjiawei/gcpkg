-- haskell/cabal 3.18.2.0 -- Official cabal-install Haskell package & build CLI.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local net = require("gcpkg.net")

return recipe.define {
    name = "haskell/cabal",
    version = "3.18.2.0",
    license = "BSD-3-Clause",
    homepage = "https://www.haskell.org/cabal/",
    description = "Cabal command-line interface (cabal-install) for Haskell",
    abi_surface = "tool",
    dependencies = { "haskell/ghc" },
    build = function(ctx)
        local ver = ctx.version or "3.18.2.0"
        local arch = (ctx.arch == "aarch64" or ctx.arch == "arm64") and "aarch64" or "x86_64"
        local url = string.format("https://downloads.haskell.org/~cabal/cabal-install-%s/cabal-install-%s-%s-linux-ubuntu22_04.tar.xz", ver, ver, arch)
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        net.prepare({ url = url, strip = 0 }, bindir, {
            cache_dir = util.join(ctx.store.root, "cache"),
            log = ctx.log,
        })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
    exports = { binaries = { "@PREFIX@/bin" } },
}
