-- Pure build procedure for chromium/components/language (//components/language:language; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/language:language",
            header_dirs = { "components/language" },
            lib_names = { "language" },
        })
    end,
}
