-- webrtc-video -- atomic webrtc component port (//video:video).
return {
    name = "webrtc/video",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic video capture, adaptation, and codec pipeline",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "chromium/build-rules", "chromium/depot-tools", "webrtc/api", "libvpx--webmproject", "chromium/libyuv" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//video:video",
            header_dirs = { "video" },
            lib_names = { "webrtc_video" },
        })
    end,
}
