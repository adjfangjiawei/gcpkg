-- AMD ROCm / HIP Toolkit Port (`ports/rocm--amd`).
return {
    build = function(ctx)
        if ctx.mode == "apt" then
            local ch = ctx.use("plugins/channels/apt")
            return ch.install(ctx, ctx.mode_def.channel)
        end
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
    end,
}
