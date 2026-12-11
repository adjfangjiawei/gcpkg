-- chromium-services-video-capture -- fine-grained atomic Chromium component (//services/video_capture:video_capture).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-services-video-capture",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/video_capture: Out-of-process camera video-capture service",
    dependencies = { "chromium-src", "depot-tools", "chromium-media-capture", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/video_capture:video_capture",
            header_dirs = { "services/video_capture" },
            lib_names = { "service_video_capture" },
        })
    end,
}
