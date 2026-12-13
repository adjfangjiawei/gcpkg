-- Pure zero-rebuild umbrella for `ports/curl` (composes `ports/curl/libcurl` and `ports/curl/cli`).
return {
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end
        local recipe = ctx.use("plugins/recipe")
        return recipe.meta().build(ctx)
    end,
}
