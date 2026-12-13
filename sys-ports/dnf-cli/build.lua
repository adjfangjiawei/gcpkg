return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "dnf", "rpm" },
            version_cmd = { "rpm", "--version" },
            version_pattern = "(%d+%.%d+[%.%d]*)",
        })
    end,
}
