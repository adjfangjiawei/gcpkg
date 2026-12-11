-- chromium-media-formats -- fine-grained atomic Chromium component (//media/formats:formats).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-media-formats",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic MP4/WebM/MPEG-TS/H264/HEVC/AV1 bitstream parsers",
    dependencies = { "chromium-src", "depot-tools", "chromium-media-base" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/formats:formats",
            header_dirs = { "media/formats" },
            lib_names = { "media_formats" },
        })
    end,
}
