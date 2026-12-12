-- lzfse-cli 1.0 -- atomic LZFSE CLI tool linking liblzfse.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local dep = assert(ctx.dep("lzfse/lib"), "gcpkg: lzfse-cli requires liblzfse")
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
