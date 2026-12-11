-- chromium-blink-fonts -- fine-grained atomic Chromium component (//third_party/blink/renderer/platform:platform).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-fonts",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic webfont loader, HarfBuzz shaper, and glyph cache",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-wtf", "harfbuzz", "freetype" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform:platform",
            header_dirs = { "third_party/blink/renderer/platform/fonts" },
            lib_names = { "blink_fonts" },
        })
    end,
}
