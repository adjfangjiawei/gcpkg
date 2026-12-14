-- sensors-cli 3.6.0 -- atomic lm-sensors CLI utility (sensors) linking libsensors.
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
        local dep = assert(ctx.dep("system-lib/lm-sensors--kernel/lib"), "gcpkg: sensors-cli requires libsensors")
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
