-- chromium-media-muxers -- fine-grained atomic Chromium component (//media/muxers:muxers).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-media-muxers",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic WebM & MP4 MediaRecorder muxers",
    dependencies = { "chromium-src", "depot-tools", "chromium-media-formats" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/muxers:muxers",
            header_dirs = { "media/muxers" },
            lib_names = { "media_muxers" },
        })
    end,
}
