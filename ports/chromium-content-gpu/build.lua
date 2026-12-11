-- chromium-content-gpu -- fine-grained atomic Chromium component (//content/gpu:gpu).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-content-gpu",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium content atomic GPU-process entry & Viz/ANGLE/Dawn host",
    dependencies = { "chromium-src", "depot-tools", "chromium-content-child", "chromium-gpu-ipc-service", "chromium-viz-service" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/gpu:gpu",
            header_dirs = { "content/gpu" },
            lib_names = { "content_gpu" },
        })
    end,
}
