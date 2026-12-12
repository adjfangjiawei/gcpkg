-- Pure build procedure for chromium/components/variations (//components/variations:variations; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/variations:variations",
            header_dirs = { "components/variations" },
            lib_names = { "variations" },
        })
    end,
}
