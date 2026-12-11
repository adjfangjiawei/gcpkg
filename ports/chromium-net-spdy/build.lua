-- chromium-net-spdy -- fine-grained atomic Chromium component (//net:net).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-net-spdy",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic HTTP/2 multiplexed session manager",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-http", "quiche-spdy" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/spdy" },
            lib_names = { "net_spdy" },
        })
    end,
}
