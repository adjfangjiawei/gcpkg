-- ireader-sdk master -- atomic C/C++ utility headers & core library for ireader/media-server.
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
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        ctx.exec({ "cp", "-af", util.join(ctx.src, "include") .. "/.", incdir .. "/" }, { log = ctx.log })
        if fs.isdir(util.join(ctx.src, "libhttp", "include")) then
            ctx.exec({ "cp", "-af", util.join(ctx.src, "libhttp", "include") .. "/.", incdir .. "/" }, { log = ctx.log })
        end
        local cc = ctx.env.CC or "cc"
        local ar = ctx.env.AR or "ar"
        local objs = {}
        local srcs = {
            util.join(ctx.src, "source", "base64.c"),
            util.join(ctx.src, "source", "digest", "md5.c"),
            util.join(ctx.src, "source", "digest", "sha.c"),
            util.join(ctx.src, "source", "uri-parse.c"),
        }
        for i, s in ipairs(srcs) do
            if fs.isfile(s) then
                local o = util.join(ctx.src, "_sdk_" .. tostring(i) .. ".o")
                ctx.exec({ cc, "-O2", "-fPIC", "-DOS_LINUX", "-I" .. incdir, "-c", s, "-o", o }, { cwd = ctx.src, log = ctx.log })
                objs[#objs + 1] = o
            end
        end
        if #objs > 0 then
            local cmd = { ar, "rcs", util.join(libdir, "libireadersdk.a") }
            for _, o in ipairs(objs) do cmd[#cmd + 1] = o end
            ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        end
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "ireadersdk" },
            binaries = {},
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
