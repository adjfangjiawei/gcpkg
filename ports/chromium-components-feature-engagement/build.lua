-- chromium-components-feature-engagement -- fine-grained atomic Chromium component (//components/feature_engagement:feature_engagement).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-feature-engagement",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/feature_engagement: In-product feature discovery & rate tracker",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-metrics" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/feature_engagement:feature_engagement",
            header_dirs = { "components/feature_engagement" },
            lib_names = { "feature_engagement" },
        })
    end,
}
