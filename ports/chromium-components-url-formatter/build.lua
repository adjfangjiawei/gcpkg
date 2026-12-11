-- chromium-components-url-formatter -- fine-grained atomic Chromium component (//components/url_formatter:url_formatter).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-url-formatter",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/url_formatter: IDN homograph-safe URL display formatter",
    dependencies = { "chromium-src", "depot-tools", "chromium-url", "icu4c" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/url_formatter:url_formatter",
            header_dirs = { "components/url_formatter" },
            lib_names = { "url_formatter" },
        })
    end,
}
