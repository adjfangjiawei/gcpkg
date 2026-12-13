return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "zypper", "rpm" },
            version_cmd = { "zypper", "--version" },
            version_pattern = "(%d+%.%d+[%.%d]*)",
        })
    end,
}
