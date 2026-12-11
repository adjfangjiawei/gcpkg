-- chromium-components-infobars -- fine-grained atomic Chromium component (//components/infobars:infobars).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-infobars",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/infobars: Browser infobar notification banner manager",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-logging" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/infobars:infobars",
            header_dirs = { "components/infobars" },
            lib_names = { "infobars" },
        })
    end,
}
