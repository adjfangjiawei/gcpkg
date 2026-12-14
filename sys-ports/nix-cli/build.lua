return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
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
