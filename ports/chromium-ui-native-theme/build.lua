-- chromium-ui-native-theme -- fine-grained atomic Chromium component (//ui/native_theme:native_theme).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-ui-native-theme",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/native_theme atomic dark/light/high-contrast OS theming",
    dependencies = { "chromium-src", "depot-tools", "chromium-gfx-color-space" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/native_theme:native_theme",
            header_dirs = { "ui/native_theme" },
            lib_names = { "native_theme" },
        })
    end,
}
