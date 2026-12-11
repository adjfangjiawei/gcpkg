-- keyutils-cli 1.6.3 -- atomic Linux kernel keyring CLI utilities (keyctl, request-key) linked against libkeyutils.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "keyutils--kernel/cli",
    version = "1.6.3",
    license = "GPL-2.0-or-later",
    homepage = "https://git.kernel.org/pub/scm/linux/kernel/git/dhowells/keyutils.git",
    description = "Atomic Linux kernel keyring CLI tools (keyctl, request-key) linked against libkeyutils",
    source = {
        url = "https://git.kernel.org/pub/scm/linux/kernel/git/dhowells/keyutils.git/snapshot/keyutils-1.6.3.tar.gz",
        sha256 = "a61d5706136ae4c05bd48f86186bcfdbd88dd8bd5107e3e195c924cfc1b39bb4",
        strip = 1,
    },
    dependencies = { "keyutils--kernel/lib" },
    build = function(ctx)
        local lib = assert(ctx.dep("keyutils--kernel/lib"), "gcpkg: keyutils-cli requires libkeyutils")
        local inc = util.join(lib.prefix, "include")
        local libdir = util.join(lib.prefix, "lib")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        ctx.exec({
            cc, "-O2", "-Wno-error",
            "-I" .. inc, "-I" .. ctx.src,
            '-DPKGBUILD="gcpkg"',
            '-DPKGVERSION="keyutils-1.6.3"',
            util.join(ctx.src, "keyctl.c"),
            util.join(ctx.src, "keyctl_testing.c"),
            util.join(ctx.src, "keyctl_watch.c"),
            "-L" .. libdir, "-Wl,-rpath," .. libdir, "-lkeyutils",
            "-o", util.join(bindir, "keyctl"),
        }, { cwd = ctx.src, log = ctx.log })
        ctx.exec({
            cc, "-O2", "-Wno-error",
            "-I" .. inc, "-I" .. ctx.src,
            '-DPKGBUILD="gcpkg"',
            '-DPKGVERSION="keyutils-1.6.3"',
            util.join(ctx.src, "request-key.c"),
            "-L" .. libdir, "-Wl,-rpath," .. libdir, "-lkeyutils",
            "-o", util.join(bindir, "request-key"),
        }, { cwd = ctx.src, log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
