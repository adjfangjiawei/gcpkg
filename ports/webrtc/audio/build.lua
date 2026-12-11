-- webrtc-audio -- atomic webrtc component port (//audio:audio).
return {
    name = "webrtc/audio",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic audio send/receive stream engine",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "chromium/build-rules", "chromium/depot-tools", "webrtc/api", "webrtc/audio-processing", "opus--xiph" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//audio:audio",
            header_dirs = { "audio" },
            lib_names = { "webrtc_audio" },
        })
    end,
}
