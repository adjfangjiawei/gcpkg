-- mmdblookup 1.12.2 -- atomic MaxMind DB CLI lookup tool linking libmaxminddb.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local dep = assert(ctx.dep("libmaxminddb"), "gcpkg: mmdblookup requires libmaxminddb")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local libdir = util.join(dep.prefix, "lib")
        ctx.exec({
            cc, "-O2", '-DPACKAGE_VERSION="1.12.2"',
            "-I" .. util.join(dep.prefix, "include"),
            util.join(ctx.src, "bin", "mmdblookup.c"),
            "-L" .. libdir,
            "-Wl,-rpath," .. libdir,
            "-lmaxminddb", "-lpthread",
            "-o", util.join(bindir, "mmdblookup"),
        }, { cwd = ctx.src, log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
