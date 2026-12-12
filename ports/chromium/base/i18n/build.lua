-- Pure build procedure for chromium/base/i18n (//base:i18n; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:i18n",
            header_dirs = { "base/i18n" },
            lib_names = { "base_i18n" },
        })
    end,
}
