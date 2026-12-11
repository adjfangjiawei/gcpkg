-- chromium-ui-views -- fine-grained atomic Chromium component (//ui/views:views).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-ui-views",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/views atomic desktop widget/layout/control toolkit",
    dependencies = { "chromium-src", "depot-tools", "chromium-ui-aura", "chromium-ui-base", "chromium-ui-native-theme" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/views:views",
            header_dirs = { "ui/views" },
            lib_names = { "views" },
        })
    end,
}
