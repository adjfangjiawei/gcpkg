-- giflib-tools 5.2.2 -- atomic giflib CLI tools linked against installed libgif.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "giflib-tools--giflib",
    version = "5.2.2",
    license = "MIT",
    homepage = "https://sourceforge.net/projects/giflib/",
    description = "Atomic giflib CLI tools (gif2rgb, gifbuild, gifclrmp, giffix, giftext, giftool) linked against libgif",
    source = {
        url = "https://sourceforge.net/projects/giflib/files/giflib-5.2.2.tar.gz/download",
        sha256 = "be7ffbd057cadebe2aa144542fd90c6838c6a083b5e8a9048b8ee3b66b29d5fb",
        strip = 1,
    },
    dependencies = { "libgif--giflib" },
    build = function(ctx)
        local libgif = assert(ctx.dep("libgif"), "gcpkg: giflib-tools requires libgif")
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
