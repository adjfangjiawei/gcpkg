-- chromium-components-cookie-config -- fine-grained atomic Chromium component (//components/cookie_config:cookie_config).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-cookie-config",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/cookie_config: OS-encrypted cookie database store config",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-cookies" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/cookie_config:cookie_config",
            header_dirs = { "components/cookie_config" },
            lib_names = { "cookie_config" },
        })
    end,
}
