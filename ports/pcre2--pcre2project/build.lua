-- Pure zero-rebuild umbrella composition for `ports/pcre2--pcre2project`.
return {
    build = function(ctx)
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end
        return ctx.use("plugins/recipe").meta({}).build(ctx)
    end,
}
