-- chromium-net-cookies -- fine-grained atomic Chromium component (//net:net).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-net-cookies",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic SameSite/CHIPS cookie store and canonicalizer",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-base" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/cookies" },
            lib_names = { "net_cookies" },
        })
    end,
}
