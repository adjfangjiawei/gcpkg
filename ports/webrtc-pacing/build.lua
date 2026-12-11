-- webrtc-pacing -- atomic webrtc component port (//modules/pacing:pacing).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "webrtc-pacing",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic smooth RTP packet pacer",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "depot-tools", "webrtc-rtc-base" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/pacing:pacing",
            header_dirs = { "modules/pacing" },
            lib_names = { "webrtc_pacing" },
        })
    end,
}
