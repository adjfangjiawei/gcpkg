-- chromium-ui-events -- fine-grained atomic Chromium component (//ui/events:events).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-ui-events",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/events atomic Key/Mouse/Touch/Scroll/Gesture event dispatch",
    dependencies = { "chromium-src", "depot-tools", "chromium-gfx-geometry" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/events:events",
            header_dirs = { "ui/events" },
            lib_names = { "events" },
        })
    end,
}
