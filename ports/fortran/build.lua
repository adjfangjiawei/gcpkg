-- Modern Fortran Toolchain Umbrella (`ports/fortran`).
return {
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        return { meta = true }
    end,
}
