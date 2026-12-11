-- chromium-ui-ozone -- fine-grained atomic Chromium component (//ui/ozone:ozone).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-ui-ozone",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/ozone atomic Wayland/X11/DRM/Headless platform abstraction",
    dependencies = { "chromium-src", "depot-tools", "chromium-ui-events", "chromium-ui-display", "chromium-ui-gl", "wayland-client" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/ozone:ozone",
            header_dirs = { "ui/ozone" },
            lib_names = { "ozone" },
        })
    end,
}
