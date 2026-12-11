-- chromium-components-translate -- fine-grained atomic Chromium component (//components/translate:translate).
return {
    name = "chromium/components/translate",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/translate: Page language detection & translation client",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/components/language", "chromium/net/url-request" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/translate:translate",
            header_dirs = { "components/translate" },
            lib_names = { "translate" },
        })
    end,
}
