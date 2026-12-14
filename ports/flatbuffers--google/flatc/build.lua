-- flatc 24.3.25 -- atomic FlatBuffers schema compiler CLI tool.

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
        local recipe = ctx.use("plugins/recipe")
        local fs = ctx.fs
        local _spec = (function()
return recipe.cmake {
    cmake = {
        defines = {
            FLATBUFFERS_BUILD_FLATLIB = "OFF",
            FLATBUFFERS_BUILD_SHAREDLIB = "OFF",
            FLATBUFFERS_BUILD_FLATC = "ON",
            FLATBUFFERS_BUILD_TESTS = "OFF",
        },
        args = {},
    },
    post_install = function(ctx)
        -- Headers belong exclusively to libflatbuffers to avoid file overlap.
        if fs.isdir(ctx.prefix .. "/include") then
            fs.rm(ctx.prefix .. "/include")
        end
    end,
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
