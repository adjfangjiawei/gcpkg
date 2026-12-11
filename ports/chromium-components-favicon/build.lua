-- chromium-components-favicon -- fine-grained atomic Chromium component (//components/favicon:favicon).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-favicon",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/favicon: Site favicon cache, SQLite store, and fetcher",
    dependencies = { "chromium-src", "depot-tools", "chromium-sql", "chromium-gfx-codec" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/favicon:favicon",
            header_dirs = { "components/favicon" },
            lib_names = { "favicon" },
        })
    end,
}
