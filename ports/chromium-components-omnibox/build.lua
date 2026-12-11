-- chromium-components-omnibox -- fine-grained atomic Chromium component (//components/omnibox:omnibox).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-omnibox",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/omnibox: URL bar autocomplete providers & ranking engine",
    dependencies = { "chromium-src", "depot-tools", "chromium-url", "chromium-components-history" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/omnibox:omnibox",
            header_dirs = { "components/omnibox" },
            lib_names = { "omnibox" },
        })
    end,
}
