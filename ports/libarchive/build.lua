-- Pure zero-rebuild umbrella for `ports/libarchive`.
return {
    build = function(ctx)
        if ctx.mode == "external" or (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider) then
            local chDef = ctx.mode_def and ctx.mode_def.channel or {}
            local ch = ctx.use(chDef.provider or "plugins/channels/pkgconfig")
            return ch.install(ctx, chDef, { version_range = ctx.doc and ctx.doc.version_range })
        end
        local recipe = ctx.use("plugins/recipe")
        return recipe.meta().build(ctx)
    end,
}
