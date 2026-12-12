-- sensors-cli 3.6.0 -- atomic lm-sensors CLI utility (sensors) linking libsensors.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local dep = assert(ctx.dep("system-lib/lm-sensors--kernel/lib"), "gcpkg: sensors-cli requires libsensors")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local libdir = util.join(dep.prefix, "lib")
        local pdir = util.join(ctx.src, "prog", "sensors")
        ctx.exec({
            cc, "-O2",
            "-I" .. ctx.src,
            "-I" .. util.join(ctx.src, "lib"),
            "-I" .. pdir,
            "-I" .. util.join(dep.prefix, "include"),
            util.join(pdir, "main.c"),
            util.join(pdir, "chips.c"),
            "-L" .. libdir,
            "-Wl,-rpath," .. libdir,
            "-lsensors", "-lm",
            "-o", util.join(bindir, "sensors"),
        }, { cwd = ctx.src, log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
