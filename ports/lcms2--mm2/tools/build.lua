-- lcms2-tools 2.16 -- atomic Little CMS CLI tools (linkicc, psicc, transicc).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "lcms2--mm2/tools",
    version = "2.16",
    license = "MIT",
    homepage = "https://www.littlecms.com",
    description = "Little CMS CLI utilities (linkicc, psicc, transicc) linked against liblcms2",
    source = {
        url = "https://github.com/mm2/Little-CMS/releases/download/lcms2.16/lcms2-2.16.tar.gz",
        sha256 = "d873d34ad8b9b4cea010631f1a6228d2087475e4dc5e763eb81acc23d9d45a51",
        strip = 1,
    },
    dependencies = { "lcms2--mm2/lib" },
    build = function(ctx)
        local dep = assert(ctx.dep("lcms2--mm2/lib"), "gcpkg: lcms2-tools requires liblcms2")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local common_dir = util.join(ctx.src, "utils", "common")
        local inc = util.join(dep.prefix, "include")
        local libdir = util.join(dep.prefix, "lib")
        for _, tool in ipairs({ "linkicc", "psicc", "transicc" }) do
            ctx.exec({
                cc, "-O2",
                "-I" .. inc,
                "-I" .. common_dir,
                util.join(ctx.src, "utils", tool, tool .. ".c"),
                util.join(common_dir, "vprf.c"),
                util.join(common_dir, "xgetopt.c"),
                "-L" .. libdir,
                "-Wl,-rpath," .. libdir,
                "-llcms2", "-lm", "-lpthread",
                "-o", util.join(bindir, tool),
            }, { cwd = ctx.src, log = ctx.log })
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
