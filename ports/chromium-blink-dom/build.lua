-- chromium-blink-dom -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/dom:dom).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-dom",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic DOM Document, Node, Element, ShadowRoot, MutationObserver",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-heap" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/dom:dom",
            header_dirs = { "third_party/blink/renderer/core/dom" },
            lib_names = { "blink_dom" },
        })
    end,
}
