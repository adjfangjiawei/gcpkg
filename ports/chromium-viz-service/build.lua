-- chromium-viz-service -- fine-grained atomic Chromium component (//components/viz/service:service).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-viz-service",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium viz atomic Display, SurfaceAggregator, and SkiaOutputDevice",
    dependencies = { "chromium-src", "depot-tools", "chromium-viz-common", "chromium-gpu-cmdbuf-service", "skia-ganesh" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/viz/service:service",
            header_dirs = { "components/viz/service" },
            lib_names = { "viz_service" },
        })
    end,
}
