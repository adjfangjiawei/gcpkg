-- dlang/ldc 1.43.0 -- LDC LLVM-based D Compiler (Clang/LLD native, includes dub).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local net = require("gcpkg.net")

return recipe.define {
    name = "dlang/ldc",
    version = "1.43.0",
    license = "BSD-3-Clause",
    homepage = "https://github.com/ldc-developers/ldc",
    description = "LDC LLVM-based D compiler (ldc2 + dub + Phobos runtime)",
    abi_surface = "tool",
    dependencies = {},
    build = function(ctx)
        local ver = ctx.version or "1.43.0"
        local arch = (ctx.arch == "aarch64" or ctx.arch == "arm64") and "aarch64" or "x86_64"
        local url = string.format("https://github.com/ldc-developers/ldc/releases/download/v%s/ldc2-%s-linux-%s.tar.xz", ver, ver, arch)
        local dst = util.join(ctx.build_dir, "ldc-bin")
        net.prepare({ url = url, strip = 1 }, dst, {
            cache_dir = util.join(ctx.store.root, "cache"),
            log = ctx.log,
        })
        fs.mkdirs(ctx.prefix)
        ctx.exec({ "cp", "-a", dst .. "/.", ctx.prefix }, { log = ctx.log })
        return {
            includes = { util.join(ctx.prefix, "import") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "phobos2-ldc", "druntime-ldc" },
            binaries = { util.join(ctx.prefix, "bin") },
        }
    end,
    exports = {
        includes = { "@PREFIX@/import" },
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}
