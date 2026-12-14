-- libsensors 3.6.0 -- atomic lm-sensors hardware monitoring C library.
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
        local j = tostring(ctx.jobs or 4)
        local link = ctx.linkage and ctx.linkage() or "static"
        local cmd = {
            "make", "-j" .. j,
            "CC=" .. ctx.env.CC,
            "BUILD_STATIC_LIB=" .. (link == "shared" and "0" or "1"),
            "BUILD_SHARED_LIB=" .. (link == "shared" and "1" or "0"),
            link == "shared" and "lib/libsensors.so.5.0.0" or "lib/libsensors.a",
        }
        ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        local libdir = util.join(ctx.prefix, "lib")
        local incdir = util.join(ctx.prefix, "include", "sensors")
        fs.mkdirs(libdir)
        fs.mkdirs(incdir)
        ctx.exec({ "sh", "-c", "cp -af lib/libsensors.a lib/libsensors.so* '" .. libdir .. "/' 2>/dev/null || true" }, { cwd = ctx.src, log = ctx.log })
        for _, h in ipairs({ "sensors.h", "error.h" }) do
            fs.copy(util.join(ctx.src, "lib", h), util.join(incdir, h))
            fs.copy(util.join(ctx.src, "lib", h), util.join(ctx.prefix, "include", h))
        end
        local res = {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { libdir },
            libs = { "sensors", "m" },
            binaries = {},
        }
        if link == "shared" then
            res.link_flags = { "-Wl,-rpath," .. libdir }
        end
        return res
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
