-- chromium-media-filters -- fine-grained atomic Chromium component (//media/filters:filters).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-media-filters",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic FFmpeg/dav1d/libvpx/Opus decoders & Demuxer",
    dependencies = { "chromium-src", "depot-tools", "chromium-media-formats", "ffmpeg-avcodec", "ffmpeg-avformat", "dav1d", "libvpx", "opus" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/filters:filters",
            header_dirs = { "media/filters" },
            lib_names = { "media_filters" },
        })
    end,
}
