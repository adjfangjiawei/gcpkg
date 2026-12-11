-- chromium-components-content-settings -- fine-grained atomic Chromium component (//components/content_settings:content_settings).
return {
    name = "chromium/components/content-settings",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/content_settings: Per-origin permission & content-setting rules",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/url", "chromium/components/prefs" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/content_settings:content_settings",
            header_dirs = { "components/content_settings" },
            lib_names = { "content_settings" },
        })
    end,
}
