-- chromium-ui-accessibility -- fine-grained atomic Chromium component (//ui/accessibility:accessibility).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-ui-accessibility",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/accessibility atomic AXTree/AXNode screen-reader bridge",
    dependencies = { "chromium-src", "depot-tools", "chromium-gfx-geometry" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/accessibility:accessibility",
            header_dirs = { "ui/accessibility" },
            lib_names = { "accessibility" },
        })
    end,
}
