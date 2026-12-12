-- Pure build procedure for chromium/components/spellcheck (//components/spellcheck:spellcheck; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/spellcheck:spellcheck",
            header_dirs = { "components/spellcheck" },
            lib_names = { "spellcheck" },
        })
    end,
}
