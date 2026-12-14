-- c-blosc 1.21.7 -- gcpkg port definition.
-- Blosc blocking compressor; links owning external codec ports (lz4, zlib, zstd) per Red Line 6.

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local ch = ctx.use(ctx.mode_def.channel.provider)
                return (ch.install or ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        return recipe.cmake({
            cmake = {
                defines = {
                    PREFER_EXTERNAL_LZ4 = "ON",
                    PREFER_EXTERNAL_ZLIB = "ON",
                    PREFER_EXTERNAL_ZSTD = "ON",
                    BUILD_TESTS = "OFF",
                    BUILD_BENCHMARKS = "OFF",
                },
                args = {},
            },
            exports = {
                includes = { "@PREFIX@/include" },
                libdirs = { "@LIBDIR@" },
                libs = { "blosc" },
                binaries = {},
            },
        }).build(ctx)
    end,
}
