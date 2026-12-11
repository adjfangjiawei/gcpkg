-- chromium-components-ukm -- fine-grained atomic Chromium component (//components/ukm:ukm).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-ukm",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/ukm: URL-Keyed Metrics structured telemetry collector",
    dependencies = { "chromium-src", "depot-tools", "chromium-components-metrics" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/ukm:ukm",
            header_dirs = { "components/ukm" },
            lib_names = { "ukm" },
        })
    end,
}
