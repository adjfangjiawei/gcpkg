-- lcms2-tools 2.16 -- atomic Little CMS CLI tools (linkicc, psicc, transicc).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local fs = ctx.fs
        local _spec = (function()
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
