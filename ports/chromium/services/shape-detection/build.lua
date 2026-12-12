-- Pure build procedure for chromium/services/shape-detection (//services/shape_detection:shape_detection; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/shape_detection:shape_detection",
            header_dirs = { "services/shape_detection" },
            lib_names = { "service_shape_detection" },
        })
    end,
}
