-- libseccomp-cli 2.6.0 -- atomic scmp_sys_resolver CLI tool linking libseccomp.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local dep = assert(ctx.dep("libseccomp"), "gcpkg: libseccomp-cli requires libseccomp")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local libdir = util.join(dep.prefix, "lib")
        ctx.exec({
            cc, "-O2",
            "-I" .. util.join(dep.prefix, "include"),
            util.join(ctx.src, "tools", "scmp_sys_resolver.c"),
            "-L" .. libdir,
            "-Wl,-rpath," .. libdir,
            "-lseccomp",
            "-o", util.join(bindir, "scmp_sys_resolver"),
        }, { cwd = ctx.src, log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
