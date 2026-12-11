-- chromium-components-history -- fine-grained atomic Chromium component (//components/history:history).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-history",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/history: Browsing history SQLite index & full-text search",
    dependencies = { "chromium-src", "depot-tools", "chromium-sql", "chromium-url" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/history:history",
            header_dirs = { "components/history" },
            lib_names = { "history" },
        })
    end,
}
