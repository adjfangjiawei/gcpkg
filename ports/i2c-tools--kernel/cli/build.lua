-- i2c-tools-cli 4.4 -- atomic I2C CLI utilities (i2cdetect/dump/get/set/transfer) linked against libi2c.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "i2c-tools--kernel/cli",
    version = "4.4",
    license = "GPL-2.0-or-later",
    homepage = "https://i2c.wiki.kernel.org",
    description = "Atomic I2C bus CLI utilities (i2cdetect, i2cdump, i2cget, i2cset, i2ctransfer) linked against libi2c",
    source = {
        url = "https://mirrors.edge.kernel.org/pub/software/utils/i2c-tools/i2c-tools-4.4.tar.xz",
        sha256 = "8b15f0a880ab87280c40cfd7235cfff28134bf14d5646c07518b1ff6642a2473",
        strip = 1,
    },
    dependencies = { "i2c-tools--kernel/lib" },
    build = function(ctx)
        local libi2c = assert(ctx.dep("i2c-tools--kernel/lib"), "gcpkg: i2c-tools-cli requires libi2c")
        local inc = util.join(libi2c.prefix, "include")
        local libdir = util.join(libi2c.prefix, "lib")
        local cc = ctx.env.CC or "cc"
        local sbindir = util.join(ctx.prefix, "sbin")
        fs.mkdirs(sbindir)
        local common = {
            util.join(ctx.src, "tools", "i2cbusses.c"),
            util.join(ctx.src, "tools", "util.c"),
        }
        local tools = { "i2cdetect", "i2cdump", "i2cget", "i2cset", "i2ctransfer" }
        for _, name in ipairs(tools) do
            local cmd = {
                cc, "-O2",
                "-I" .. inc,
                "-I" .. ctx.src,
                "-I" .. util.join(ctx.src, "include"),
                "-I" .. util.join(ctx.src, "tools"),
                util.join(ctx.src, "tools", name .. ".c"),
                common[1], common[2],
                "-L" .. libdir,
                "-Wl,-rpath," .. libdir,
                "-li2c",
                "-o", util.join(sbindir, name),
            }
            ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = { sbindir } }
    end,
}
