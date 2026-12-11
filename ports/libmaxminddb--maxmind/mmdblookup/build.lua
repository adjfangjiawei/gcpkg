-- mmdblookup 1.12.2 -- atomic MaxMind DB CLI lookup tool linking libmaxminddb.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "libmaxminddb--maxmind/mmdblookup",
    version = "1.12.2",
    license = "Apache-2.0",
    homepage = "https://github.com/maxmind/libmaxminddb",
    description = "MaxMind DB / GeoIP CLI lookup tool linking atomic libmaxminddb",
    source = {
        url = "https://codeload.github.com/maxmind/libmaxminddb/tar.gz/refs/tags/1.12.2",
        sha256 = "c325cb952d512b12a715e0a08aedff0d16791db528dc3f23af576057398d66ab",
        strip = 1,
    },
    dependencies = { "libmaxminddb--maxmind" },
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
