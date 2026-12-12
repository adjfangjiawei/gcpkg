-- Pure build procedure for chromium/url (//url:url; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//url:url",
            header_dirs = { "url" },
            lib_names = { "url" },
        })
    end,
}
