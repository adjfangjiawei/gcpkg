return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "pkg-config" },
            version_cmd = { "pkg-config", "--version" },
            version_pattern = "(%d+%.%d+[%.%d]*)",
        })
    end,
}
