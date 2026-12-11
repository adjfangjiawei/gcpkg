-- sensors-cli 3.6.0 -- atomic lm-sensors CLI utility (sensors) linking libsensors.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "lm-sensors--kernel/cli",
    version = "3.6.0",
    license = "GPL-2.0",
    homepage = "https://hwmon.wiki.kernel.org/lm_sensors",
    description = "Hardware monitoring CLI tool (sensors) linking atomic libsensors",
    source = {
        url = "https://codeload.github.com/lm-sensors/lm-sensors/tar.gz/refs/tags/V3-6-0",
        sha256 = "0591f9fa0339f0d15e75326d0365871c2d4e2ed8aa1ff759b3a55d3734b7d197",
        strip = 1,
    },
    dependencies = { "lm-sensors--kernel/lib" },
    build = function(ctx)
        local dep = assert(ctx.dep("lm-sensors--kernel/lib"), "gcpkg: sensors-cli requires libsensors")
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
