-- chromium-viz-common -- fine-grained atomic Chromium component (//components/viz/common:common).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-viz-common",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium viz atomic FrameSinkId, CompositorFrame, RenderPass, BeginFrame",
    dependencies = { "chromium-src", "depot-tools", "chromium-gfx-geometry", "chromium-cc-base" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/viz/common:common",
            header_dirs = { "components/viz/common" },
            lib_names = { "viz_common" },
        })
    end,
}
