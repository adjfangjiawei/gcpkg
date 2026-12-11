-- dmd 2.114.0 -- Official D Reference Compiler (binary release port).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local net = require("gcpkg.net")

return recipe.define {
    name = "dmd--dlang",
    version = "2.114.0",
    license = "BSL-1.0",
    homepage = "https://dlang.org",
    description = "Official D Programming Language Reference Compiler (DMD) and Phobos",
    abi_surface = "tool",
    dependencies = {},
    build = function(ctx)
        local ver = ctx.version or "2.114.0"
        local url = string.format("https://downloads.dlang.org/releases/2.x/%s/dmd.%s.linux.tar.xz", ver, ver)
        local dst = util.join(ctx.build_dir, "dmd-bin")
        net.prepare({ url = url, strip = 1 }, dst, {
            cache_dir = util.join(ctx.store.root, "cache"),
            log = ctx.log,
        })
        fs.mkdirs(ctx.prefix)
        ctx.exec({ "cp", "-a", dst .. "/.", ctx.prefix }, { log = ctx.log })
        return {
            includes = { util.join(ctx.prefix, "src", "phobos"), util.join(ctx.prefix, "src", "druntime", "import") },
            libdirs = { util.join(ctx.prefix, "linux", "lib64") },
            libs = { "phobos2" },
            binaries = { util.join(ctx.prefix, "linux", "bin64") },
        }
    end,
    exports = {
        libdirs = { "@PREFIX@/linux/lib64" },
        binaries = { "@PREFIX@/linux/bin64" },
    },
}
