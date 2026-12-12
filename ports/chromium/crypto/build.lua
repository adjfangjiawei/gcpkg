-- Pure build procedure for chromium/crypto (//crypto:crypto; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//crypto:crypto",
            header_dirs = { "crypto" },
            lib_names = { "crcrypto" },
        })
    end,
}
