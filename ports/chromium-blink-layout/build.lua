-- chromium-blink-layout -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/layout:layout).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-layout",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic LayoutNG block/inline/flexbox/grid/table layout engine",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-css", "chromium-blink-fonts" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/layout:layout",
            header_dirs = { "third_party/blink/renderer/core/layout" },
            lib_names = { "blink_layout" },
        })
    end,
}
