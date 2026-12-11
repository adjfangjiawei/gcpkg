-- chromium-components-captive-portal -- fine-grained atomic Chromium component (//components/captive_portal:captive_portal).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-captive-portal",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/captive_portal: Wi-Fi captive portal probe detector",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-http" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/captive_portal:captive_portal",
            header_dirs = { "components/captive_portal" },
            lib_names = { "captive_portal" },
        })
    end,
}
