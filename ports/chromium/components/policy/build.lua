-- Pure build procedure for chromium/components/policy (//components/policy:policy; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/policy:policy",
            header_dirs = { "components/policy" },
            lib_names = { "policy" },
        })
    end,
}
