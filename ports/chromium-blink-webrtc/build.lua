-- chromium-blink-webrtc -- fine-grained atomic Chromium component (//third_party/blink/renderer/modules/peerconnection:peerconnection).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-webrtc",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic RTCPeerConnection / MediaStream WebRTC JS module",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-frame", "webrtc-pc" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/modules/peerconnection:peerconnection",
            header_dirs = { "third_party/blink/renderer/modules/peerconnection" },
            lib_names = { "blink_webrtc" },
        })
    end,
}
