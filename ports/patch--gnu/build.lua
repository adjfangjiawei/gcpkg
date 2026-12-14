-- Umbrella composition for `ports/patch--gnu`: Stage-0 external/OS channel or zero-rebuild forward to atomic `ports/patch--gnu/cli`.
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode == "external" then
            return ctx.use("plugins/channels/external").bind_external(ctx, ctx.mode_def.probe or {})
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            return ctx.use("plugins/recipe").install_channel(ctx)
        end
        local res = ctx.use("plugins/recipe").meta({}).build(ctx)
        local cli = ctx.dep("ports/patch--gnu/cli")
        if cli then
            res.binaries = cli.binaries
            res.bin_map = cli.bin_map
        end
        res.exports_link_artifacts = false
        return res
    end,
}
