-- chromium-components-prefs -- fine-grained atomic Chromium component (//components/prefs:prefs).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-prefs",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/prefs: Hierarchical PrefService user/policy JSON store",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-json" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/prefs:prefs",
            header_dirs = { "components/prefs" },
            lib_names = { "prefs" },
        })
    end,
}
