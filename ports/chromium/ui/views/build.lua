-- Pure build procedure for chromium/ui/views (//ui/views:views; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/views:views",
            header_dirs = { "ui/views" },
            lib_names = { "views" },
        })
    end,
}
