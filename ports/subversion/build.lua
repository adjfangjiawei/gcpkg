-- Apache Subversion CLI (`ports/subversion`) (Boundary #71).
return {
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        local ch = ctx.use("plugins/channels/apt")
        return ch.install(ctx, ctx.mode_def and ctx.mode_def.channel or {})
    end,
}
