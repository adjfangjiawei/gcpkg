-- libkeyutils 1.6.3 -- atomic Linux kernel keyring C library (no CLI utilities).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "keyutils--kernel/lib",
    version = "1.6.3",
    license = "LGPL-2.1-or-later",
    homepage = "https://git.kernel.org/pub/scm/linux/kernel/git/dhowells/keyutils.git",
    description = "Atomic Linux kernel keyring C library (libkeyutils + keyutils.h)",
    source = {
        url = "https://git.kernel.org/pub/scm/linux/kernel/git/dhowells/keyutils.git/snapshot/keyutils-1.6.3.tar.gz",
        sha256 = "a61d5706136ae4c05bd48f86186bcfdbd88dd8bd5107e3e195c924cfc1b39bb4",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local cc = ctx.env.CC or "cc"
        local ar = ctx.env.AR or "ar"
        local link = ctx.linkage and ctx.linkage() or "static"
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        ctx.exec({ "cp", "-f", util.join(ctx.src, "keyutils.h"), util.join(incdir, "keyutils.h") }, { log = ctx.log })
        local obj = util.join(ctx.src, "_keyutils.o")
        ctx.exec({
            cc, "-O2", "-fPIC", "-I" .. ctx.src,
            '-DPKGBUILD="gcpkg"',
            '-DPKGVERSION="keyutils-1.6.3"',
            '-DAPIVERSION="libkeyutils-1.10"',
            "-c", util.join(ctx.src, "keyutils.c"),
            "-o", obj,
        }, { cwd = ctx.src, log = ctx.log })
        if link == "shared" then
            ctx.exec({
                cc, "-shared", "-Wl,-soname,libkeyutils.so.1", obj,
                "-o", util.join(libdir, "libkeyutils.so.1.10"),
            }, { cwd = ctx.src, log = ctx.log })
            ctx.exec({ "ln", "-sf", "libkeyutils.so.1.10", util.join(libdir, "libkeyutils.so.1") }, { log = ctx.log })
            ctx.exec({ "ln", "-sf", "libkeyutils.so.1", util.join(libdir, "libkeyutils.so") }, { log = ctx.log })
        else
            ctx.exec({ ar, "rcs", util.join(libdir, "libkeyutils.a"), obj }, { cwd = ctx.src, log = ctx.log })
        end
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "keyutils" },
            binaries = {},
        }
    end,
}
