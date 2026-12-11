-- chromium-media-base -- fine-grained atomic Chromium component (//media/base:base).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-media-base",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic AudioBus, VideoFrame, DecoderBuffer, Pipeline",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-task", "chromium-gfx-geometry" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/base:base",
            header_dirs = { "media/base" },
            lib_names = { "media_base" },
        })
    end,
}
