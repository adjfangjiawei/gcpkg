-- webrtc-p2p -- atomic webrtc component port (//p2p:rtc_p2p).
return {
    name = "webrtc/p2p",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic ICE/STUN/TURN/DTLS peer-to-peer transport",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "chromium/build-rules", "chromium/depot-tools", "webrtc/rtc-base", "boringssl--google/ssl" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//p2p:rtc_p2p",
            header_dirs = { "p2p" },
            lib_names = { "webrtc_p2p" },
        })
    end,
}
