return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "conan" },
            version_cmd = { "conan", "--version" },
            version_pattern = "(%d+%.%d+[%.%d]*)",
        })
    end,
}
