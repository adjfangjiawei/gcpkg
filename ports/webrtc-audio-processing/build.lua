-- webrtc-audio-processing -- atomic webrtc component port (//modules/audio_processing:audio_processing).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "webrtc-audio-processing",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic AEC3/NS/AGC2 acoustic echo cancellation & noise suppression",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "depot-tools", "webrtc-rtc-base" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/audio_processing:audio_processing",
            header_dirs = { "modules/audio_processing" },
            lib_names = { "webrtc_apm" },
        })
    end,
}
