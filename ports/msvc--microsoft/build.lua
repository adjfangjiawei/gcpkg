-- Microsoft Visual C++ Build Tools (`ports/msvc--microsoft`).
return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
    end,
}
