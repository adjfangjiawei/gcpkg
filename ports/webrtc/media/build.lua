-- webrtc-media -- atomic webrtc component port (//media:rtc_media).
return {
    name = "webrtc/media",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic media engine glue",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "chromium/build-rules", "chromium/depot-tools", "webrtc/audio", "webrtc/video", "webrtc/rtp-rtcp" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media:rtc_media",
            header_dirs = { "media" },
            lib_names = { "webrtc_media" },
        })
    end,
}
