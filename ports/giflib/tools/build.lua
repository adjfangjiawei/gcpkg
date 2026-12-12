-- giflib-tools 5.2.2 -- atomic giflib CLI tools linked against installed libgif.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local libgif = assert(ctx.dep("giflib/lib"), "gcpkg: giflib-tools requires libgif")
        local inc = util.join(libgif.prefix, "include")
        local libdir = util.join(libgif.prefix, "lib")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local usrcs = {
            util.join(ctx.src, "qprintf.c"),
            util.join(ctx.src, "quantize.c"),
            util.join(ctx.src, "getarg.c"),
        }
        local tools = { "gif2rgb", "gifbuild", "gifclrmp", "giffix", "giftext", "giftool" }
        for _, name in ipairs(tools) do
            local cmd = {
                cc, "-std=gnu99", "-O2",
                "-I" .. inc,
                "-I" .. ctx.src,
                util.join(ctx.src, name .. ".c"),
            }
            for _, u in ipairs(usrcs) do
                cmd[#cmd + 1] = u
            end
            cmd[#cmd + 1] = "-L" .. libdir
            cmd[#cmd + 1] = "-Wl,-rpath," .. libdir
            cmd[#cmd + 1] = "-lgif"
            cmd[#cmd + 1] = "-lm"
            cmd[#cmd + 1] = "-o"
            cmd[#cmd + 1] = util.join(bindir, name)
            ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        end
        return {
            includes = {},
            libdirs = {},
            libs = {},
            binaries = { bindir },
        }
    end,
}
