-- chromium-services-preferences -- fine-grained atomic Chromium component (//services/preferences:preferences).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-services-preferences",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/preferences: Cross-process PrefService Mojo broker",
    dependencies = { "chromium-src", "depot-tools", "chromium-components-prefs", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/preferences:preferences",
            header_dirs = { "services/preferences" },
            lib_names = { "service_preferences" },
        })
    end,
}
