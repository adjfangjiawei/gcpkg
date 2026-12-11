-- dotnet 9.0.321 -- Official Microsoft .NET SDK prebuilt port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local net = require("gcpkg.net")

return recipe.define {
    name = "dotnet--microsoft",
    version = "9.0.321",
    license = "MIT",
    homepage = "https://dotnet.microsoft.com",
    description = "Microsoft .NET SDK and runtime (dotnet CLI)",
    abi_surface = "tool",
    dependencies = {},
    build = function(ctx)
        local ver = ctx.version or "9.0.321"
        local arch = (ctx.arch == "aarch64" or ctx.arch == "arm64") and "arm64" or "x64"
        local url = string.format("https://builds.dotnet.microsoft.com/dotnet/Sdk/%s/dotnet-sdk-%s-linux-%s.tar.gz", ver, ver, arch)
        fs.mkdirs(ctx.prefix)
        net.prepare({ url = url, strip = 0 }, ctx.prefix, {
            cache_dir = util.join(ctx.store.root, "cache"),
            log = ctx.log,
        })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { ctx.prefix } }
    end,
    exports = { binaries = { "@PREFIX@" } },
}
