-- chromium-components-metrics -- fine-grained atomic Chromium component (//components/metrics:metrics).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-metrics",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/metrics: UMA telemetry protobuf log & upload service",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-metrics", "protobuf-lite" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/metrics:metrics",
            header_dirs = { "components/metrics" },
            lib_names = { "metrics" },
        })
    end,
}
