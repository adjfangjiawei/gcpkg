-- chromium-components-language -- fine-grained atomic Chromium component (//components/language:language).
return {
    name = "chromium/components/language",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/language: CLD3 / Accept-Language user language model",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/components/prefs" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/language:language",
            header_dirs = { "components/language" },
            lib_names = { "language" },
        })
    end,
}
