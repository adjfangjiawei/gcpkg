-- lzfse-cli 1.0 -- atomic LZFSE CLI tool linking liblzfse.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "lzfse-cli--lzfse",
    version = "1.0",
    license = "BSD-3-Clause",
    homepage = "https://github.com/lzfse/lzfse",
    description = "Apple LZFSE compression CLI utility linking atomic liblzfse",
    source = {
        url = "https://codeload.github.com/lzfse/lzfse/tar.gz/refs/tags/lzfse-1.0",
        sha256 = "cf85f373f09e9177c0b21dbfbb427efaedc02d035d2aade65eb58a3cbf9ad267",
        strip = 1,
    },
    dependencies = { "liblzfse--lzfse" },
    build = function(ctx)
        local dep = assert(ctx.dep("liblzfse"), "gcpkg: lzfse-cli requires liblzfse")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local libdir = util.join(dep.prefix, "lib")
        ctx.exec({
            cc, "-std=c99", "-O2",
            "-I" .. util.join(dep.prefix, "include"),
            util.join(ctx.src, "src", "lzfse_main.c"),
            "-L" .. libdir,
            "-Wl,-rpath," .. libdir,
            "-llzfse",
            "-o", util.join(bindir, "lzfse"),
        }, { cwd = ctx.src, log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
