-- libdeflate-cli 1.26 -- atomic libdeflate-gzip / libdeflate-gunzip CLI linking libdeflate.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "libdeflate--ebiggers/cli",
    version = "1.26",
    license = "MIT",
    homepage = "https://github.com/ebiggers/libdeflate",
    description = "Fast gzip/gunzip CLI tool linking atomic libdeflate",
    source = {
        url = "https://codeload.github.com/ebiggers/libdeflate/tar.gz/refs/tags/v1.26",
        sha256 = "bba03fffc5538576213675ce6968fcff6ce2e67d82e4d5febea2d05f9f13cf85",
        strip = 1,
    },
    dependencies = { "libdeflate--ebiggers" },
    build = function(ctx)
        local dep = assert(ctx.dep("libdeflate"), "gcpkg: libdeflate-cli requires libdeflate")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        local cfgdir = util.join(ctx.src, "programs", "_gcpkg_cfg")
        fs.mkdirs(bindir)
        fs.mkdirs(cfgdir)
        fs.write(util.join(cfgdir, "config.h"), [[
#define HAVE_CLOCK_GETTIME 1
#define HAVE_FUTIMENS 1
#define HAVE_POSIX_FADVISE 1
#define HAVE_POSIX_MADVISE 1
#define HAVE_STAT_NANOSECOND_PRECISION 1
]])
        local libdir = util.join(dep.prefix, "lib")
        local out_gzip = util.join(bindir, "libdeflate-gzip")
        ctx.exec({
            cc, "-O2", "-std=c11", "-DHAVE_CONFIG_H", "-D_GNU_SOURCE",
            "-I" .. cfgdir,
            "-I" .. util.join(dep.prefix, "include"),
            "-I" .. ctx.src,
            "-I" .. util.join(ctx.src, "programs"),
            util.join(ctx.src, "programs", "gzip.c"),
            util.join(ctx.src, "programs", "prog_util.c"),
            util.join(ctx.src, "programs", "tgetopt.c"),
            "-L" .. libdir,
            "-Wl,-rpath," .. libdir,
            "-ldeflate",
            "-o", out_gzip,
        }, { cwd = ctx.src, log = ctx.log })
        ctx.exec({ "ln", "-sf", "libdeflate-gzip", util.join(bindir, "libdeflate-gunzip") }, { log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
