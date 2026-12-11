-- chromium-cc-animation -- fine-grained atomic Chromium component (//cc/animation:animation).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-cc-animation",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic compositor-thread CSS/scroll keyframe animations",
    dependencies = { "chromium-src", "depot-tools", "chromium-cc-base" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/animation:animation",
            header_dirs = { "cc/animation" },
            lib_names = { "cc_animation" },
        })
    end,
}
