-- libgif 5.2.2 -- atomic GIF encoding/decoding library (no CLI utilities).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "libgif--giflib",
    version = "5.2.2",
    license = "MIT",
    homepage = "https://sourceforge.net/projects/giflib/",
    description = "Atomic GIF image encoding and decoding C library (libgif)",
    source = {
        url = "https://sourceforge.net/projects/giflib/files/giflib-5.2.2.tar.gz/download",
        sha256 = "be7ffbd057cadebe2aa144542fd90c6838c6a083b5e8a9048b8ee3b66b29d5fb",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local j = tostring(ctx.jobs or 4)
        local cc = "CC=" .. ctx.env.CC
        local opts = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local vars = util.merge(mo.vars or {}, opts.vars or {})
        local link = ctx.linkage and ctx.linkage() or "static"
        local target = (link == "shared") and "libgif.so" or "libgif.a"
        local bcmd = { "make", "-j" .. j, cc, target }
        for _, k in ipairs(util.keys(vars)) do
            if tostring(vars[k]) ~= "" then
                bcmd[#bcmd + 1] = k .. "=" .. tostring(vars[k])
            end
        end
        ctx.exec(bcmd, { cwd = ctx.src, log = ctx.log })
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        ctx.exec({ "cp", "-f", util.join(ctx.src, "gif_lib.h"), util.join(incdir, "gif_lib.h") }, { log = ctx.log })
        if link == "shared" then
            ctx.exec({ "cp", "-f", util.join(ctx.src, "libgif.so"), util.join(libdir, "libgif.so.7.2.0") }, { log = ctx.log })
            ctx.exec({ "ln", "-sf", "libgif.so.7.2.0", util.join(libdir, "libgif.so.7") }, { log = ctx.log })
            ctx.exec({ "ln", "-sf", "libgif.so.7", util.join(libdir, "libgif.so") }, { log = ctx.log })
        else
            ctx.exec({ "cp", "-f", util.join(ctx.src, "libgif.a"), util.join(libdir, "libgif.a") }, { log = ctx.log })
        end
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "gif" },
            binaries = {},
        }
    end,
}
