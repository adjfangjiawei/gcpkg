-- chromium-cc-paint -- fine-grained atomic Chromium component (//cc/paint:paint).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-cc-paint",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic PaintOp display-list serialization & Skia playback",
    dependencies = { "chromium-src", "depot-tools", "chromium-cc-base", "skia-core" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/paint:paint",
            header_dirs = { "cc/paint" },
            lib_names = { "cc_paint" },
        })
    end,
}
