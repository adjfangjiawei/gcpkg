-- chromium-base-i18n -- fine-grained atomic Chromium component (//base:i18n).
return {
    name = "chromium/base/i18n",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic ICU4C internationalization & collation helpers",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/strings", "icu4c--unicode-org" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:i18n",
            header_dirs = { "base/i18n" },
            lib_names = { "base_i18n" },
        })
    end,
}
