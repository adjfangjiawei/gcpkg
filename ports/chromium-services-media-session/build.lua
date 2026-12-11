-- chromium-services-media-session -- fine-grained atomic Chromium component (//services/media_session:media_session).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-services-media-session",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/media_session: OS media-key & Now-Playing metadata service",
    dependencies = { "chromium-src", "depot-tools", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/media_session:media_session",
            header_dirs = { "services/media_session" },
            lib_names = { "service_media_session" },
        })
    end,
}
