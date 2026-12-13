return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "port" },
            search_dirs = { "/opt/local/bin" },
            version_cmd = { "port", "version" },
            version_pattern = "(%d+%.%d+[%.%d]*)",
        })
    end,
}
