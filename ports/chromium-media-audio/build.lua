-- chromium-media-audio -- fine-grained atomic Chromium component (//media/audio:audio).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-media-audio",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic ALSA/PulseAudio/CoreAudio/WASAPI audio I/O",
    dependencies = { "chromium-src", "depot-tools", "chromium-media-base", "alsa-lib" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/audio:audio",
            header_dirs = { "media/audio" },
            lib_names = { "media_audio" },
        })
    end,
}
