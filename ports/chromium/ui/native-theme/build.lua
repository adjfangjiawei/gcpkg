-- chromium-ui-native-theme -- fine-grained atomic Chromium component (//ui/native_theme:native_theme).
return {
    name = "chromium/ui/native-theme",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/native_theme atomic dark/light/high-contrast OS theming",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/gfx/color-space" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/native_theme:native_theme",
            header_dirs = { "ui/native_theme" },
            lib_names = { "native_theme" },
        })
    end,
}
