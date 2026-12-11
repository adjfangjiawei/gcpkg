-- chromium-services-audio -- fine-grained atomic Chromium component (//services/audio:audio).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-services-audio",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/audio: Sandboxed out-of-process Audio Service",
    dependencies = { "chromium-src", "depot-tools", "chromium-media-audio", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/audio:audio",
            header_dirs = { "services/audio" },
            lib_names = { "service_audio" },
        })
    end,
}
