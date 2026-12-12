-- Pure build procedure for chromium/components/payments (//components/payments:payments; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/payments:payments",
            header_dirs = { "components/payments" },
            lib_names = { "payments" },
        })
    end,
}
