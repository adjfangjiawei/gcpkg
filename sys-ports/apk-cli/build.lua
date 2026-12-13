return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "apk" },
            version_cmd = { "apk", "--version" },
            version_pattern = "(%d+%.%d+[%.%d]*)",
        })
    end,
}
