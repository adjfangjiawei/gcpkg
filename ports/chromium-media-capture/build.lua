-- chromium-media-capture -- fine-grained atomic Chromium component (//media/capture:capture).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-media-capture",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic V4L2/PipeWire/Screen camera & desktop capture",
    dependencies = { "chromium-src", "depot-tools", "chromium-media-video", "libyuv" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/capture:capture",
            header_dirs = { "media/capture" },
            lib_names = { "media_capture" },
        })
    end,
}
