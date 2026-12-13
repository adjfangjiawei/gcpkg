return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "sudo" },
            version_cmd = { "sudo", "--version" },
            version_pattern = "(%d+%.%d+[%.%d]*)",
        })
    end,
}
