-- chromium-services-video-capture -- fine-grained atomic Chromium component (//services/video_capture:video_capture).
return {
    name = "chromium/services/video-capture",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/video_capture: Out-of-process camera video-capture service",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/media/capture", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/video_capture:video_capture",
            header_dirs = { "services/video_capture" },
            lib_names = { "service_video_capture" },
        })
    end,
}
