-- chromium-media-webrtc -- fine-grained atomic Chromium component (//media/webrtc:webrtc).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-media-webrtc",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic WebRTC audio processing bridge",
    dependencies = { "chromium-src", "depot-tools", "chromium-media-audio", "webrtc-audio-processing" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/webrtc:webrtc",
            header_dirs = { "media/webrtc" },
            lib_names = { "media_webrtc" },
        })
    end,
}
