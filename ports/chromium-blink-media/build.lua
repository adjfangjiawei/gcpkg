-- chromium-blink-media -- fine-grained atomic Chromium component (//third_party/blink/renderer/platform/media:media).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-media",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic WebMediaPlayerImpl HTML5 audio/video player",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-graphics", "chromium-media-filters" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform/media:media",
            header_dirs = { "third_party/blink/renderer/platform/media" },
            lib_names = { "blink_media" },
        })
    end,
}
