-- webrtc-api -- atomic webrtc component port (//api:libjingle_peerconnection_api).
return {
    name = "webrtc/api",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic public C++ PeerConnection & media interfaces",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "chromium/build-rules", "chromium/depot-tools", "webrtc/rtc-base" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//api:libjingle_peerconnection_api",
            header_dirs = { "api" },
            lib_names = { "webrtc_api" },
        })
    end,
}
