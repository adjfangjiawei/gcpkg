return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "choco" },
            version_cmd = { "choco", "--version" },
            version_pattern = "(%d+%.%d+[%.%d]*)",
        })
    end,
}
