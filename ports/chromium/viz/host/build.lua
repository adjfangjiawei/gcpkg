-- Pure build procedure for chromium/viz/host (//components/viz/host:host; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/viz/host:host",
            header_dirs = { "components/viz/host" },
            lib_names = { "viz_host" },
        })
    end,
}
