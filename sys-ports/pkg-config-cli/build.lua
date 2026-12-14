return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            any_of_binaries = { "pkg-config", "pkgconf" },
            version_cmd = { "@first", "--version" },
            version_pattern = "(%d+%.%d+[%.%d]*)",
        })
    end,
}
