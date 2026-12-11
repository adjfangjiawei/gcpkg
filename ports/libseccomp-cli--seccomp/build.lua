-- libseccomp-cli 2.6.0 -- atomic scmp_sys_resolver CLI tool linking libseccomp.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "libseccomp-cli--seccomp",
    version = "2.6.0",
    license = "LGPL-2.1",
    homepage = "https://github.com/seccomp/libseccomp",
    description = "Atomic libseccomp CLI tool (scmp_sys_resolver) linking libseccomp",
    source = {
        url = "https://github.com/seccomp/libseccomp/releases/download/v2.6.0/libseccomp-2.6.0.tar.gz",
        sha256 = "83b6085232d1588c379dc9b9cae47bb37407cf262e6e74993c61ba72d2a784dc",
        strip = 1,
    },
    dependencies = { "libseccomp--seccomp" },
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
