return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "nix" },
            optional_binaries_list = { "nix-env" },
            version_cmd = { "nix", "--version" },
            version_pattern = "(%d+%.%d+[%.%d]*)",
        })
    end,
}
