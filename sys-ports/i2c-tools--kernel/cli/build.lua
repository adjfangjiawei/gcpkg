-- i2c-tools-cli 4.4 -- atomic I2C CLI utilities (i2cdetect/dump/get/set/transfer) linked against libi2c.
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
        local libi2c = assert(ctx.dep("system-lib/i2c-tools--kernel/lib"), "gcpkg: i2c-tools-cli requires libi2c")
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
