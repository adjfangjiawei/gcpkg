-- Pure build procedure for chromium/cc/metrics (//cc/metrics:metrics; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/metrics:metrics",
            header_dirs = { "cc/metrics" },
            lib_names = { "cc_metrics" },
        })
    end,
}
