-- giflib-tools 5.2.2 -- atomic giflib CLI tools linked against installed libgif.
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
