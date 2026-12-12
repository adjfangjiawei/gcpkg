-- Pure build procedure for chromium/components/translate (//components/translate:translate; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/translate:translate",
            header_dirs = { "components/translate" },
            lib_names = { "translate" },
        })
    end,
}
