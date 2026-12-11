-- chromium-components-version-info -- fine-grained atomic Chromium component (//components/version_info:version_info).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-version-info",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/version_info: Chromium channel & version metadata library",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-strings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/version_info:version_info",
            header_dirs = { "components/version_info" },
            lib_names = { "version_info" },
        })
    end,
}
