-- chromium-services-metrics -- fine-grained atomic Chromium component (//services/metrics:metrics).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-services-metrics",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/metrics: Cross-process UKM/UMA metrics Mojo service",
    dependencies = { "chromium-src", "depot-tools", "chromium-components-metrics", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/metrics:metrics",
            header_dirs = { "services/metrics" },
            lib_names = { "service_metrics" },
        })
    end,
}
