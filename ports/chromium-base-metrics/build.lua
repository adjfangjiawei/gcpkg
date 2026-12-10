-- chromium-base-metrics -- fine-grained atomic Chromium component (//base:base).
local chromium = require("gcpkg.chromium_modular")
return {
    name = "chromium-base-metrics",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic Histogram, UserMetrics, StatisticsRecorder",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-synchronization", "chromium-base-time" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/metrics" },
            lib_names = { "base_metrics" },
        })
    end,
}
