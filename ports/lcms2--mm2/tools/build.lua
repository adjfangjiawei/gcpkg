-- lcms2-tools 2.16 -- atomic Little CMS CLI tools (linkicc, psicc, transicc).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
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
