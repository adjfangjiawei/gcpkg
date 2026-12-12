-- Pure build procedure for chromium/cc/base (//cc/base:base; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/base:base",
            header_dirs = { "cc/base" },
            lib_names = { "cc_base" },
        })
    end,
}
