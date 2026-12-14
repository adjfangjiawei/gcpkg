-- Pure build procedure for chromium/components/page-load-metrics (//components/page_load_metrics:page_load_metrics; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/page_load_metrics:page_load_metrics",
            header_dirs = { "components/page_load_metrics" },
            lib_names = { "page_load_metrics" },
        })
    end,
}
