-- infer 1.3.0 -- Facebook Infer static analyzer (prebuilt binary / source port).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local net = require("gcpkg.net")

return recipe.define {
    name = "infer--facebook",
    version = "1.3.0",
    license = "MIT",
    homepage = "https://fbinfer.com",
    description = "Facebook Infer static analyzer for C, C++, Objective-C, and Java",
    abi_surface = "tool",
    dependencies = {},
    build = function(ctx)
        local ver = ctx.version or "1.3.0"
        local osName = (ctx.os or "linux"):lower()
        local url
        if osName == "darwin" or osName == "macos" then
            url = string.format("https://github.com/facebook/infer/releases/download/v%s/infer-osx-arm64-v%s.tar.xz", ver, ver)
        else
            url = string.format("https://github.com/facebook/infer/releases/download/v%s/infer-linux-x86_64-v%s.tar.xz", ver, ver)
        end
        local dst = util.join(ctx.build_dir, "infer-bin")
        net.prepare({ url = url, strip = 1 }, dst, {
            cache_dir = util.join(ctx.store.root, "cache"),
            log = ctx.log,
        })
        fs.mkdirs(ctx.prefix)
        ctx.exec({ "cp", "-a", dst .. "/.", ctx.prefix }, { log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { util.join(ctx.prefix, "bin") } }
    end,
    exports = { binaries = { "@PREFIX@/bin" } },
}
