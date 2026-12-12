-- Pure build procedure for chromium/content/app (//content/app:app; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/app:app",
            header_dirs = { "content/app" },
            lib_names = { "content_app" },
        })
    end,
}
