-- chromium-blink-paint -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/paint:paint).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-paint",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic paint property trees & display-list painter",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-layout", "chromium-blink-graphics" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/paint:paint",
            header_dirs = { "third_party/blink/renderer/core/paint" },
            lib_names = { "blink_paint" },
        })
    end,
}
