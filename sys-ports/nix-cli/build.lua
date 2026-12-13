return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "nix", "nix-env" },
            version_cmd = { "nix", "--version" },
            version_pattern = "(%d+%.%d+[%.%d]*)",
        })
    end,
}
