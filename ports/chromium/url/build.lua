-- chromium-url -- fine-grained atomic Chromium component (//url:url).
return {
    name = "chromium/url",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic GURL RFC 3986 URL parser & canonicalizer",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/strings", "icu4c--unicode-org" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//url:url",
            header_dirs = { "url" },
            lib_names = { "url" },
        })
    end,
}
