-- chromium-components-signin -- fine-grained atomic Chromium component (//components/signin:signin).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-signin",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/signin: OAuth2 IdentityManager & token service",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-url-request", "chromium-components-prefs" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/signin:signin",
            header_dirs = { "components/signin" },
            lib_names = { "signin" },
        })
    end,
}
