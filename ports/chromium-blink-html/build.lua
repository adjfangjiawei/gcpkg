-- chromium-blink-html -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/html:html).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-html",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic HTML5 parser, forms, media, and canvas elements",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-dom", "chromium-blink-layout" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/html:html",
            header_dirs = { "third_party/blink/renderer/core/html" },
            lib_names = { "blink_html" },
        })
    end,
}
