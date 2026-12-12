-- Pure build procedure for chromium/components/tracing (//components/tracing:tracing; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/tracing:tracing",
            header_dirs = { "components/tracing" },
            lib_names = { "tracing" },
        })
    end,
}
