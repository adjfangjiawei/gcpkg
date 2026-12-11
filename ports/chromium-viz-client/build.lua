-- chromium-viz-client -- fine-grained atomic Chromium component (//components/viz/client:client).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-viz-client",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium viz atomic ClientLayerTreeFrameSink & SharedBitmapManager",
    dependencies = { "chromium-src", "depot-tools", "chromium-viz-common", "chromium-gpu-ipc-client" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/viz/client:client",
            header_dirs = { "components/viz/client" },
            lib_names = { "viz_client" },
        })
    end,
}
