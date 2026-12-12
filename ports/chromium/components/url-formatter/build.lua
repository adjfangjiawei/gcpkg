-- Pure build procedure for chromium/components/url-formatter (//components/url_formatter:url_formatter; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/url_formatter:url_formatter",
            header_dirs = { "components/url_formatter" },
            lib_names = { "url_formatter" },
        })
    end,
}
