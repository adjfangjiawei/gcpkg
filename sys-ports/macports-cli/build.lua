return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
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
