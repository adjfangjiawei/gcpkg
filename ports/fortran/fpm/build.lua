-- fortran/fpm 0.14.0 -- Official Fortran Package Manager (prebuilt CLI).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local net = require("gcpkg.net")

return recipe.define {
    name = "fortran/fpm",
    version = "0.14.0",
    license = "MIT",
    homepage = "https://fpm.fortran-lang.org",
    description = "Fortran Package Manager (fpm) build system and package manager CLI",
    abi_surface = "tool",
    dependencies = {},
    build = function(ctx)
        local ver = ctx.version or "0.14.0"
        local arch = (ctx.arch == "aarch64" or ctx.arch == "arm64") and "aarch64" or "x86_64"
        local url = string.format("https://github.com/fortran-lang/fpm/releases/download/v%s/fpm-%s-linux-%s", ver, ver, arch)
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local dst = util.join(bindir, "fpm")
        net.download(url, dst, { log = ctx.log })
        ctx.exec({ "chmod", "+x", dst }, { log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
    exports = { binaries = { "@PREFIX@/bin" } },
}
