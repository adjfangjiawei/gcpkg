return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, { binaries = { "scoop" } })
    end,
}
