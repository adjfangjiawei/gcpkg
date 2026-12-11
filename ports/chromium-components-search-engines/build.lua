-- chromium-components-search-engines -- fine-grained atomic Chromium component (//components/search_engines:search_engines).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-search-engines",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/search_engines: OpenSearch TemplateURL & default search manager",
    dependencies = { "chromium-src", "depot-tools", "chromium-sql", "chromium-url" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/search_engines:search_engines",
            header_dirs = { "components/search_engines" },
            lib_names = { "search_engines" },
        })
    end,
}
