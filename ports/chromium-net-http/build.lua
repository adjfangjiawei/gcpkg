-- chromium-net-http -- fine-grained atomic Chromium component (//net:net).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-net-http",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic HTTP transaction, cache, auth, and HSTS engine",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-socket", "chromium-net-cookies", "chromium-net-filter" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/http" },
            lib_names = { "net_http" },
        })
    end,
}
