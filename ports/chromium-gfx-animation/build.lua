-- chromium-gfx-animation -- fine-grained atomic Chromium component (//ui/gfx/animation:animation).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gfx-animation",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gfx atomic Linear/Slide/Tween UI animations",
    dependencies = { "chromium-src", "depot-tools", "chromium-gfx-geometry", "chromium-base-time" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx/animation:animation",
            header_dirs = { "ui/gfx/animation" },
            lib_names = { "animation" },
        })
    end,
}
