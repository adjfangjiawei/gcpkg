-- chromium-ui-display -- fine-grained atomic Chromium component (//ui/display:display).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-ui-display",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/display atomic multi-monitor DPI/HDR display manager",
    dependencies = { "chromium-src", "depot-tools", "chromium-gfx-geometry" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/display:display",
            header_dirs = { "ui/display" },
            lib_names = { "display" },
        })
    end,
}
