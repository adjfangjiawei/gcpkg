-- Pure build procedure for chromium/media/base (//media/base:base; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/base:base",
            header_dirs = { "media/base" },
            lib_names = { "media_base" },
        })
    end,
}
