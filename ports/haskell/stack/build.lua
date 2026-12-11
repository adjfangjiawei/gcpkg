-- haskell/stack 3.11.1 -- Haskell Tool Stack prebuilt CLI port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local net = require("gcpkg.net")

return recipe.define {
    name = "haskell/stack",
    version = "3.11.1",
    license = "BSD-3-Clause",
    homepage = "https://docs.haskellstack.org",
    description = "Haskell Tool Stack cross-platform build and dependency tool",
    abi_surface = "tool",
    dependencies = {},
    build = function(ctx)
        local ver = ctx.version or "3.11.1"
        local arch = (ctx.arch == "aarch64" or ctx.arch == "arm64") and "aarch64" or "x86_64"
        local url = string.format("https://github.com/commercialhaskell/stack/releases/download/v%s/stack-%s-linux-%s.tar.gz", ver, ver, arch)
        local dst = util.join(ctx.build_dir, "stack-bin")
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        net.prepare({ url = url, strip = 1 }, dst, {
            cache_dir = util.join(ctx.store.root, "cache"),
            log = ctx.log,
        })
        ctx.exec({ "cp", "-a", util.join(dst, "stack"), util.join(bindir, "stack") }, { log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
    exports = { binaries = { "@PREFIX@/bin" } },
}
