-- webrtc-congestion-control -- atomic webrtc component port (//modules/congestion_controller:congestion_controller).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "webrtc-congestion-control",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic GCC/BBR real-time bandwidth estimator",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "depot-tools", "webrtc-rtc-base" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/congestion_controller:congestion_controller",
            header_dirs = { "modules/congestion_controller" },
            lib_names = { "webrtc_cc" },
        })
    end,
}
