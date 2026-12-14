-- trafficmonitor--zhongyang219 -- Windows desktop application port (zero host Program Files scan in source mode).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local fs = ctx.fs
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        local bindir = util.join(ctx.prefix, "bin")
        local srcdir = util.join(ctx.prefix, "share", "trafficmonitor--zhongyang219", "src")
        fs.mkdirs(bindir)
        fs.mkdirs(srcdir)
        if ctx.src and fs.isdir(ctx.src) then
            fs.copy_tree(ctx.src, srcdir)
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
