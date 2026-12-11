-- webrtc-p2p -- atomic webrtc component port (//p2p:rtc_p2p).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "webrtc-p2p",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic ICE/STUN/TURN/DTLS peer-to-peer transport",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "depot-tools", "webrtc-rtc-base", "boringssl-ssl" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//p2p:rtc_p2p",
            header_dirs = { "p2p" },
            lib_names = { "webrtc_p2p" },
        })
    end,
}
