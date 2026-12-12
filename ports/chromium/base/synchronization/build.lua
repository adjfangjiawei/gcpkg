-- Pure build procedure for chromium/base/synchronization (//base:base; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/synchronization" },
            lib_names = { "base_sync" },
        })
    end,
}
