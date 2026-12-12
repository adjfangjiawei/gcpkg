-- libbase64-cli 0.5.2 -- atomic base64 CLI executable linking libbase64.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local dep = assert(ctx.dep("libbase64"), "gcpkg: libbase64-cli requires libbase64")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local libdir = util.join(dep.prefix, "lib")
        ctx.exec({
            cc, "-O2",
            "-I" .. util.join(dep.prefix, "include"),
            util.join(ctx.src, "bin", "base64.c"),
            "-L" .. libdir,
            "-Wl,-rpath," .. libdir,
            "-lbase64",
            "-o", util.join(bindir, "base64"),
        }, { cwd = ctx.src, log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
