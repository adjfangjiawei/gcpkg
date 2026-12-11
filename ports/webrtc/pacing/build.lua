-- webrtc-pacing -- atomic webrtc component port (//modules/pacing:pacing).
return {
    name = "webrtc/pacing",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic smooth RTP packet pacer",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "chromium/build-rules", "chromium/depot-tools", "webrtc/rtc-base" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/pacing:pacing",
            header_dirs = { "modules/pacing" },
            lib_names = { "webrtc_pacing" },
        })
    end,
}
