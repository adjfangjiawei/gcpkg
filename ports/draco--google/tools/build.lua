-- draco-tools 1.5.7 -- atomic Draco CLI utilities (draco_encoder, draco_decoder) linking libdraco.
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
        local libdraco = assert(ctx.dep("draco--google/lib"), "gcpkg: draco-tools requires libdraco")
        local inc = util.join(libdraco.prefix, "include")
        local libdir = util.join(libdraco.prefix, "lib")
        local cxx = ctx.env.CXX or "c++"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local tools = {
            { name = "draco_encoder", src = util.join(ctx.src, "src", "draco", "tools", "draco_encoder.cc") },
            { name = "draco_decoder", src = util.join(ctx.src, "src", "draco", "tools", "draco_decoder.cc") },
        }
        for _, t in ipairs(tools) do
            local out = util.join(bindir, t.name)
            ctx.exec({
                cxx, "-std=c++17", "-O2",
                "-I" .. inc,
                "-I" .. util.join(ctx.src, "src"),
                t.src,
                "-L" .. libdir,
                "-Wl,-rpath," .. libdir,
                "-ldraco",
                "-o", out,
            }, { cwd = ctx.src, log = ctx.log })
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
