-- chromium-media-webrtc -- fine-grained atomic Chromium component (//media/webrtc:webrtc).
return {
    name = "chromium/media/webrtc",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic WebRTC audio processing bridge",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/media/audio", "webrtc/audio-processing" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/webrtc:webrtc",
            header_dirs = { "media/webrtc" },
            lib_names = { "media_webrtc" },
        })
    end,
}
