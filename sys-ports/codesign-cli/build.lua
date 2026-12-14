return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {
            binaries = { "codesign", "install_name_tool", "otool" },
            search_dirs = { "/usr/bin" },
        })
    end,
}
