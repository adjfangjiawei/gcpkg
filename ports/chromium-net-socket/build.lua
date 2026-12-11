-- chromium-net-socket -- fine-grained atomic Chromium component (//net:net).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-net-socket",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic TCP/UDP/TLS/SSL client & server socket pools",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-base", "chromium-net-cert" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/socket" },
            lib_names = { "net_socket" },
        })
    end,
}
