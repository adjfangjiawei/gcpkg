-- chromium-url -- fine-grained atomic Chromium component (//url:url).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-url",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic GURL RFC 3986 URL parser & canonicalizer",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-strings", "icu4c" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//url:url",
            header_dirs = { "url" },
            lib_names = { "url" },
        })
    end,
}
