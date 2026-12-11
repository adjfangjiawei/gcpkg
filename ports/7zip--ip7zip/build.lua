-- 7zip 26.06.1 -- Official 7-Zip standalone archiver (7zz) built from C/C++ source.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "7zip--ip7zip",
    version = "26.06.1",
    license = "LGPL-2.1-or-later",
    homepage = "https://www.7-zip.org",
    description = "7-Zip high-compression file archiver (7zz CLI)",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/ip7zip/7zip/tar.gz/refs/tags/26.06.1",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local bundleDir = util.join(ctx.src, "CPP", "7zip", "Bundles", "Alone2")
        local mk = "makefile.gcc"
        ctx.exec({
            "make", "-j" .. tostring(ctx.jobs or 4), "-f", mk,
            "CC=" .. (ctx.cc or "clang"),
            "CXX=" .. (ctx.cxx or "clang++"),
        }, { cwd = bundleDir, log = ctx.log, env = ctx.env })
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        ctx.exec({ "cp", "-a", util.join(bundleDir, "_o", "7zz"), util.join(bindir, "7zz") }, { log = ctx.log })
        fs.symlink("7zz", util.join(bindir, "7z"))
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
    exports = { binaries = { "@PREFIX@/bin" } },
}
