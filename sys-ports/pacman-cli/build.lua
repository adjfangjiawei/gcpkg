return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "pacman" },
            version_cmd = { "pacman", "--version" },
            version_pattern = "Pacman v(%d+%.%d+[%.%d]*)",
        })
    end,
}
