-- chromium-ui-compositor -- fine-grained atomic Chromium component (//ui/compositor:compositor).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-ui-compositor",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/compositor atomic Layer/Compositor UI animation tree",
    dependencies = { "chromium-src", "depot-tools", "chromium-cc-trees", "chromium-viz-host" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/compositor:compositor",
            header_dirs = { "ui/compositor" },
            lib_names = { "compositor" },
        })
    end,
}
