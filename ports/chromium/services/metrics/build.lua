-- Pure build procedure for chromium/services/metrics (//services/metrics:metrics; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/metrics:metrics",
            header_dirs = { "services/metrics" },
            lib_names = { "service_metrics" },
        })
    end,
}
