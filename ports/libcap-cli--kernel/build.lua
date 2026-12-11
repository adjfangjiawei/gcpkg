-- libcap-cli 2.76 -- atomic Linux capabilities CLI tools (capsh, getcap, getpcaps, setcap).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "libcap-cli--kernel",
    version = "2.76",
    license = "BSD-3-Clause",
    homepage = "https://sites.google.com/site/fullycapable",
    description = "Linux capabilities CLI utilities (capsh, getcap, getpcaps, setcap) linking libcap",
    source = {
        url = "https://mirrors.edge.kernel.org/pub/linux/libs/security/linux-privs/libcap2/libcap-2.76.tar.xz",
        sha256 = "629da4ab29900d0f7fcc36227073743119925fd711c99a1689bbf5c9b40c8e6f",
        strip = 1,
    },
    dependencies = { "libcap--kernel" },
    build = function(ctx)
        local dep = assert(ctx.dep("libcap"), "gcpkg: libcap-cli requires libcap")
        local cc = ctx.env.CC or "cc"
        local sbindir = util.join(ctx.prefix, "sbin")
        fs.mkdirs(sbindir)
        local inc = util.join(dep.prefix, "include")
        local srcinc = util.join(ctx.src, "libcap", "include")
        local uapi = util.join(ctx.src, "libcap", "include", "uapi")
        local progs = util.join(ctx.src, "progs")
        local libdir = util.join(dep.prefix, "lib")
        for _, prog in ipairs({ "getpcaps", "getcap", "setcap" }) do
            ctx.exec({
                cc, "-O2", "-D_LARGEFILE64_SOURCE", "-D_FILE_OFFSET_BITS=64",
                "-I" .. inc, "-I" .. srcinc, "-I" .. uapi, "-I" .. progs,
                util.join(progs, prog .. ".c"),
                "-L" .. libdir, "-Wl,-rpath," .. libdir, "-lcap",
                "-o", util.join(sbindir, prog),
            }, { cwd = ctx.src, log = ctx.log })
        end
        ctx.exec({
            cc, "-O2", "-D_LARGEFILE64_SOURCE", "-D_FILE_OFFSET_BITS=64", '-DSHELL="/bin/bash"',
            "-I" .. inc, "-I" .. srcinc, "-I" .. uapi, "-I" .. progs,
            util.join(progs, "capsh.c"),
            util.join(progs, "capshdoc.c"),
            "-L" .. libdir, "-Wl,-rpath," .. libdir, "-lcap",
            "-o", util.join(sbindir, "capsh"),
        }, { cwd = ctx.src, log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { sbindir } }
    end,
}
