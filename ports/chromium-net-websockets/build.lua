-- chromium-net-websockets -- fine-grained atomic Chromium component (//net:net).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-net-websockets",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic RFC 6455 WebSocket stream implementation",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-http" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/websockets" },
            lib_names = { "net_websockets" },
        })
    end,
}
