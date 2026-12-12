-- Pure build procedure for chromium/components/ssl-errors (//components/ssl_errors:ssl_errors; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/ssl_errors:ssl_errors",
            header_dirs = { "components/ssl_errors" },
            lib_names = { "ssl_errors" },
        })
    end,
}
