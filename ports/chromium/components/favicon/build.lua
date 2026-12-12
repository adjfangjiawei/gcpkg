-- Pure build procedure for chromium/components/favicon (//components/favicon:favicon; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/favicon:favicon",
            header_dirs = { "components/favicon" },
            lib_names = { "favicon" },
        })
    end,
}
