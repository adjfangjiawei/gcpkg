-- chromium-ui-aura -- fine-grained atomic Chromium component (//ui/aura:aura).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-ui-aura",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/aura atomic cross-platform window tree manager",
    dependencies = { "chromium-src", "depot-tools", "chromium-ui-compositor", "chromium-ui-ozone" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/aura:aura",
            header_dirs = { "ui/aura" },
            lib_names = { "aura" },
        })
    end,
}
