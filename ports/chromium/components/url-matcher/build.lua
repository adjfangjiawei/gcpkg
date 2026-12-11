-- chromium-components-url-matcher -- fine-grained atomic Chromium component (//components/url_matcher:url_matcher).
return {
    name = "chromium/components/url-matcher",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/url_matcher: Fast Aho-Corasick URL substring/regex matcher",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/url", "re2--google" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/url_matcher:url_matcher",
            header_dirs = { "components/url_matcher" },
            lib_names = { "url_matcher" },
        })
    end,
}
