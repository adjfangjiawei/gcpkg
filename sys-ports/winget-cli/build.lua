return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "winget" },
            version_cmd = { "winget", "--version" },
            version_pattern = "v?(%d+%.%d+[%.%d]*)",
        })
    end,
}
