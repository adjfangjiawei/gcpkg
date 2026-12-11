-- chromium-components-spellcheck -- fine-grained atomic Chromium component (//components/spellcheck:spellcheck).
return {
    name = "chromium/components/spellcheck",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/spellcheck: Hunspell dictionary & spellcheck engine",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/strings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/spellcheck:spellcheck",
            header_dirs = { "components/spellcheck" },
            lib_names = { "spellcheck" },
        })
    end,
}
