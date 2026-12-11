-- webrtc-rtp-rtcp -- atomic webrtc component port (//modules/rtp_rtcp:rtp_rtcp).
return {
    name = "webrtc/rtp-rtcp",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic RTP/RTCP packetizer, FEC, and NACK/RTX engine",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "chromium/build-rules", "chromium/depot-tools", "webrtc/rtc-base", "libsrtp--cisco" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/rtp_rtcp:rtp_rtcp",
            header_dirs = { "modules/rtp_rtcp" },
            lib_names = { "webrtc_rtp_rtcp" },
        })
    end,
}
