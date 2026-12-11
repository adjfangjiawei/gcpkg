-- chromium-components-url-matcher -- fine-grained atomic Chromium component (//components/url_matcher:url_matcher).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-url-matcher",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/url_matcher: Fast Aho-Corasick URL substring/regex matcher",
    dependencies = { "chromium-src", "depot-tools", "chromium-url", "re2" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/url_matcher:url_matcher",
            header_dirs = { "components/url_matcher" },
            lib_names = { "url_matcher" },
        })
    end,
}
