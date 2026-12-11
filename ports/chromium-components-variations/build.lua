-- chromium-components-variations -- fine-grained atomic Chromium component (//components/variations:variations).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-variations",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/variations: Finch A/B experiment seed & field-trial engine",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-metrics", "protobuf-lite" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/variations:variations",
            header_dirs = { "components/variations" },
            lib_names = { "variations" },
        })
    end,
}
