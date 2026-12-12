-- Pure build procedure for chromium/media/filters (//media/filters:filters; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/filters:filters",
            header_dirs = { "media/filters" },
            lib_names = { "media_filters" },
        })
    end,
}
