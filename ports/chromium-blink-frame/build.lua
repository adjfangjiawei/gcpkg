-- chromium-blink-frame -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/frame:frame).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-frame",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic LocalFrame, LocalDOMWindow, and V8 bindings bridge",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-html", "v8-core" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/frame:frame",
            header_dirs = { "third_party/blink/renderer/core/frame" },
            lib_names = { "blink_frame" },
        })
    end,
}
