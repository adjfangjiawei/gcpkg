-- giflib 5.2.2 -- gcpkg port definition.
-- Hand-written Makefile; custom build(ctx) passes PREFIX and wrapper CC.

local fs = require("gcpkg.fs")

return {
    name = "giflib",
    version = "5.2.2",
    license = "MIT",
    homepage = "https://sourceforge.net/projects/giflib/",
    description = "GIF image encoding/decoding library",
    source = {
        url = "https://sourceforge.net/projects/giflib/files/giflib-5.2.2.tar.gz/download",
        sha256 = "be7ffbd057cadebe2aa144542fd90c6838c6a083b5e8a9048b8ee3b66b29d5fb",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local util = require("gcpkg.util")
        local j = tostring(ctx.jobs or 4)
        local cc = "CC=" .. ctx.env.CC
        local opts = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local vars = util.merge(mo.vars or {}, opts.vars or {})
        local extra = ctx.all_args and ctx.all_args() or {}
        local bcmd = { "make", "-j" .. j, cc }
        local icmd = { "make", opts.install_target or "install", "PREFIX=" .. ctx.prefix, cc }
        for _, k in ipairs(util.keys(vars)) do
            local kv = k .. "=" .. tostring(vars[k])
            bcmd[#bcmd + 1] = kv
            icmd[#icmd + 1] = kv
        end
        for _, a in ipairs(extra) do
            bcmd[#bcmd + 1] = a
            icmd[#icmd + 1] = a
        end
        local targets = opts.targets
        if not targets or #targets == 0 then
            local link = ctx.linkage and ctx.linkage() or nil
            if link == "static" then
                targets = { "libgif.a" }
                icmd = { "make", opts.install_target or "install-include", "PREFIX=" .. ctx.prefix, cc }
            elseif link == "shared" then
                targets = { "libgif.so" }
            end
        end
        for _, t in ipairs(targets or {}) do bcmd[#bcmd + 1] = tostring(t) end
        ctx.exec(bcmd, { cwd = ctx.src, log = ctx.log })
        ctx.exec(icmd, { cwd = ctx.src, log = ctx.log })
        if ctx.linkage and ctx.linkage() == "static" and not opts.install_target then
            fs.mkdirs(util.join(ctx.prefix, "lib"))
            ctx.exec({ "cp", "-f", util.join(ctx.src, "libgif.a"),
                       util.join(ctx.prefix, "lib", "libgif.a") }, { log = ctx.log })
        end
        return {
            includes = { ctx.prefix .. "/include" },
            libdirs  = { ctx.prefix .. "/lib" },
            libs     = {
            "gif",
          },
            binaries = {},
        }
    end,

}
